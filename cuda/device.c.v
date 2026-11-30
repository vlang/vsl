// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

import sync

// init_cuda initializes the CUDA driver API. Must be called before any device operations.
// Thread-safe — calling multiple times is safe (returns immediately after first call).
fn init_cuda() ! {
	status := C.cuInit(0)
	if status != 0 {
		return error('cuda: cuInit failed (status ${status})')
	}
}

// CudaDevice represents a CUDA device with its cuBLAS and cuDNN handles.
// It wraps all GPU resource management for the CUDA backend.
@[heap]
pub struct CudaDevice {
pub mut:
	// device_id is the CUDA device ordinal (0, 1, ...).
	device_id int
	// name is the human-readable device name (e.g. "NVIDIA GeForce RTX 4060").
	name string
	// handle is the CUDA device handle (CUdevice for driver API).
	handle int
	// ctx is the CUDA context for this device (driver API), if created.
	ctx CudaContext
	// cublas is the cuBLAS context handle.
	cublas CublasHandle
	// cudnn is the cuDNN context handle.
	cudnn CudnnHandle
	// stream is the CUDA stream used for operations.
	stream CudaStream
	// pool is the reusable device-memory buffer pool owned by this device.
	pool &GpuBufferPool = unsafe { nil }
mut:
	// kernel_mu guards the lazily loaded kernel module cache.
	kernel_mu &sync.Mutex = unsafe { nil }
	// kernel_modules maps a module key to its loaded CUmodule.
	kernel_modules map[string]voidptr
	// kernel_funcs maps "module/function" to its CUfunction.
	kernel_funcs map[string]voidptr
}

// release releases all CUDA resources (stream, buffer pool, cuBLAS, cuDNN, context).
pub fn (mut d CudaDevice) release() ! {
	if !isnil(d.stream) {
		C.cudaStreamSynchronize(d.stream)
	}
	d.unload_kernels()
	if !isnil(d.pool) {
		mut p := unsafe { d.pool }
		p.destroy()
		d.pool = unsafe { nil }
	}
	if d.cublas != 0 {
		status := C.cublasDestroy_v2(d.cublas)
		if status != cublas_status_success {
			return error('cuda: failed to destroy cuBLAS handle: ${cublas_error(status)}')
		}
		d.cublas = 0
	}
	if d.cudnn != 0 {
		status := C.cudnnDestroy(d.cudnn)
		if status != cudnn_status_success {
			return error('cuda: failed to destroy cuDNN handle: ${cudnn_error(status)}')
		}
		d.cudnn = 0
	}
	if !isnil(d.stream) {
		stream_status := C.cudaStreamDestroy(d.stream)
		if stream_status != 0 {
			return error('cuda: failed to destroy CUDA stream: ${cuda_error(stream_status)}')
		}
		d.stream = CudaStream(unsafe { nil })
	}
	if d.ctx != CudaContext(0) {
		C.cuCtxDestroy(d.ctx)
		d.ctx = CudaContext(0)
	}
}

// init initializes CUDA stream, cuBLAS/cuDNN handles, and buffer pool for this device.
pub fn (mut d CudaDevice) init() ! {
	// Set the runtime API device — this creates a runtime context on the GPU.
	// cuBLAS and cuDNN use the runtime API, so this is the only context needed.
	// We manage it purely through the runtime API (cudaSetDevice) rather than
	// mixing in the driver API context creation, which can conflict.
	cuda_set_dev_status := C.cudaSetDevice(d.device_id)
	if cuda_set_dev_status != 0 {
		return error('cuda: cudaSetDevice(${d.device_id}) failed: ${cuda_error(cuda_set_dev_status)}')
	}

	// Create dedicated CUDA stream for this device.
	mut stream := CudaStream(unsafe { nil })
	stream_status := C.cudaStreamCreate(&stream)
	if stream_status != 0 {
		return error('cuda: cudaStreamCreate failed: ${cuda_error(stream_status)}')
	}
	d.stream = stream

	// Create cuBLAS handle and bind it to the device stream.
	mut cublas := CublasHandle(0)
	status := C.cublasCreate_v2(&cublas)
	if status != cublas_status_success {
		C.cudaStreamDestroy(d.stream)
		d.stream = CudaStream(unsafe { nil })
		return error('cuda: failed to create cuBLAS handle: ${cublas_error(status)}')
	}
	d.cublas = cublas
	cublas_stream_status := C.cublasSetStream_v2(d.cublas, d.stream)
	if cublas_stream_status != cublas_status_success {
		C.cublasDestroy_v2(d.cublas)
		d.cublas = 0
		C.cudaStreamDestroy(d.stream)
		d.stream = CudaStream(unsafe { nil })
		return error('cuda: failed to bind cuBLAS stream: ${cublas_error(cublas_stream_status)}')
	}

	// Create cuDNN handle and bind it to the device stream.
	mut cudnn := CudnnHandle(0)
	cudnn_status := C.cudnnCreate(&cudnn)
	if cudnn_status != cudnn_status_success {
		C.cublasDestroy_v2(d.cublas)
		d.cublas = 0
		C.cudaStreamDestroy(d.stream)
		d.stream = CudaStream(unsafe { nil })
		return error('cuda: failed to create cuDNN handle: ${cudnn_error(cudnn_status)}')
	}
	d.cudnn = cudnn
	cudnn_stream_status := C.cudnnSetStream(d.cudnn, d.stream)
	if cudnn_stream_status != cudnn_status_success {
		C.cudnnDestroy(d.cudnn)
		d.cudnn = 0
		C.cublasDestroy_v2(d.cublas)
		d.cublas = 0
		C.cudaStreamDestroy(d.stream)
		d.stream = CudaStream(unsafe { nil })
		return error('cuda: failed to bind cuDNN stream: ${cudnn_error(cudnn_stream_status)}')
	}

	d.pool = new_buffer_pool(d.device_id, PoolConfig{})
	d.kernel_mu = sync.new_mutex()
}

// synchronize blocks until all queued operations on this device's stream complete.
pub fn (d &CudaDevice) synchronize() ! {
	if isnil(d.stream) {
		return
	}
	status := C.cudaStreamSynchronize(d.stream)
	if status != 0 {
		return error('cuda: cudaStreamSynchronize failed: ${cuda_error(status)}')
	}
}

// pool_stats returns a snapshot of buffer pool telemetry for this device.
pub fn (d &CudaDevice) pool_stats() PoolStats {
	if isnil(d.pool) {
		return PoolStats{}
	}
	mut p := unsafe { d.pool }
	return p.stats()
}

// trim_pool synchronizes the device stream and evicts cached pool buffers down to target_bytes.
pub fn (d &CudaDevice) trim_pool(target_bytes u64) int {
	if isnil(d.pool) {
		return 0
	}
	d.synchronize() or {}
	mut p := unsafe { d.pool }
	return p.trim(target_bytes)
}

// clear_pool synchronizes the device stream and frees all cached buffers in the device pool.
pub fn (d &CudaDevice) clear_pool() {
	if isnil(d.pool) {
		return
	}
	d.synchronize() or {}
	mut p := unsafe { d.pool }
	p.clear()
}

// device_mem_info returns (free_bytes, total_bytes) of VRAM on the specified CUDA device.
pub fn device_mem_info(device_id int) !(u64, u64) {
	set_status := C.cudaSetDevice(device_id)
	if set_status != 0 {
		return error('cuda: cudaSetDevice(${device_id}) failed: ${cuda_error(set_status)}')
	}
	mut free_bytes := u64(0)
	mut total_bytes := u64(0)
	status := C.cudaMemGetInfo(&free_bytes, &total_bytes)
	if status != 0 {
		return error('cuda: cudaMemGetInfo failed: ${cuda_error(status)}')
	}
	return free_bytes, total_bytes
}

// get_device_count returns the number of available CUDA devices.
// Calls cuInit internally if not yet initialized.
pub fn get_device_count() !int {
	init_cuda()!
	mut count := 0
	status := C.cuDeviceGetCount(&count)
	if status != 0 {
		return error('cuda: cuDeviceGetCount failed (status ${status})')
	}
	if count == 0 {
		return error('cuda: no CUDA devices found')
	}
	return count
}

// get_device returns the CUDA device with the given index (0-based).
pub fn get_device(index int) !&CudaDevice {
	count := get_device_count()!
	if index < 0 || index >= count {
		return error('cuda: device index ${index} out of range (have ${count} devices)')
	}
	init_cuda()!

	// Allocate device struct and get the CUDA device handle via driver API.
	mut d := &CudaDevice{
		device_id: index
	}
	status := C.cuDeviceGet(&d.handle, index)
	if status != 0 {
		return error('cuda: cuDeviceGet failed for index ${index} (status ${status})')
	}

	// Get device name via driver API.
	mut name_buf := [256]u8{}
	C.cuDeviceGetName(&name_buf[0], 256, d.handle)
	d.name = unsafe { tos(&name_buf[0], 256) }

	// Note: we do NOT create a driver-API context here (no cuCtxCreate).
	// The runtime API (cudaSetDevice) manages its own context, and
	// cuBLAS/cuDNN work fine with just the runtime context.
	d.init()!
	return d
}

// get_default_device returns the first available CUDA device.
// Convenience wrapper; equivalent to get_device(0).
pub fn get_default_device() !&CudaDevice {
	return get_device(0)
}
