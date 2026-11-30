// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

// cudaRuntimeGetVersion returns the CUDA runtime version as 1000*major + 10*minor.
fn C.cudaRuntimeGetVersion(version &int) int

// cudaDriverGetVersion returns the newest CUDA version supported by the installed driver.
fn C.cudaDriverGetVersion(version &int) int

// cublasGetVersion_v2 returns the cuBLAS library version of the loaded library.
fn C.cublasGetVersion_v2(handle CublasHandle, version &int) CublasStatus

// cudnnGetVersion returns the cuDNN library version (major*10000 + minor*100 + patch).
fn C.cudnnGetVersion() u64

// cudaEventCreate creates a CUDA event.
fn C.cudaEventCreate(event &voidptr) int

// cudaEventDestroy destroys a CUDA event.
fn C.cudaEventDestroy(event voidptr) int

// cudaEventRecord records an event on a stream.
fn C.cudaEventRecord(event voidptr, stream CudaStream) int

// cudaEventSynchronize waits until an event has been recorded.
fn C.cudaEventSynchronize(event voidptr) int

// cudaEventElapsedTime reports the elapsed milliseconds between two recorded events.
fn C.cudaEventElapsedTime(ms &f32, start voidptr, end voidptr) int

// RuntimeInfo describes the CUDA software stack a device runs on. Versions use NVIDIA's
// encoding: CUDA is 1000*major + 10*minor, cuDNN is 10000*major + 100*minor + patch, and
// cuBLAS is 10000*major + 100*minor + patch.
pub struct RuntimeInfo {
pub:
	// device_name is the device name without trailing NUL bytes.
	device_name string
	// runtime_version is the CUDA runtime (cudart) version.
	runtime_version int
	// driver_version is the newest CUDA version the installed driver supports.
	driver_version int
	// cublas_version is the loaded cuBLAS version.
	cublas_version int
	// cudnn_version is the loaded cuDNN version.
	cudnn_version int
}

// runtime_info reports the device name and the CUDA runtime, driver, cuBLAS and cuDNN
// versions. It requires an initialized device and fails when any version query fails.
pub fn (d &CudaDevice) runtime_info() !RuntimeInfo {
	mut runtime := 0
	mut driver := 0
	mut blas := 0
	st_runtime := C.cudaRuntimeGetVersion(&runtime)
	if st_runtime != 0 {
		return error('cuda: cudaRuntimeGetVersion failed: ${cuda_error(st_runtime)}')
	}
	st_driver := C.cudaDriverGetVersion(&driver)
	if st_driver != 0 {
		return error('cuda: cudaDriverGetVersion failed: ${cuda_error(st_driver)}')
	}
	st_blas := C.cublasGetVersion_v2(d.cublas, &blas)
	if st_blas != cublas_status_success {
		return error('cuda: cublasGetVersion failed: ${cublas_error(st_blas)}')
	}
	return RuntimeInfo{
		device_name:     d.name.trim_right('\x00')
		runtime_version: runtime
		driver_version:  driver
		cublas_version:  blas
		cudnn_version:   int(C.cudnnGetVersion())
	}
}

// StreamTimer measures GPU-side elapsed time between two points of a device stream with
// CUDA events, so asynchronous kernel launches are timed without host transfers.
@[heap]
pub struct StreamTimer {
mut:
	start_event voidptr
	end_event   voidptr
}

// new_stream_timer creates the start and end events of a StreamTimer.
pub fn new_stream_timer() !&StreamTimer {
	mut t := &StreamTimer{}
	mut s := unsafe { nil }
	mut e := unsafe { nil }
	st := C.cudaEventCreate(&s)
	if st != 0 {
		return error('cuda: cudaEventCreate failed: ${cuda_error(st)}')
	}
	st2 := C.cudaEventCreate(&e)
	if st2 != 0 {
		C.cudaEventDestroy(s)
		return error('cuda: cudaEventCreate failed: ${cuda_error(st2)}')
	}
	t.start_event = s
	t.end_event = e
	return t
}

// begin records the start event on the device stream.
pub fn (t &StreamTimer) begin(d &CudaDevice) ! {
	st := C.cudaEventRecord(t.start_event, d.stream)
	if st != 0 {
		return error('cuda: cudaEventRecord(start) failed: ${cuda_error(st)}')
	}
}

// end records the end event, waits for it, and returns the elapsed milliseconds since begin.
pub fn (t &StreamTimer) end(d &CudaDevice) !f64 {
	st := C.cudaEventRecord(t.end_event, d.stream)
	if st != 0 {
		return error('cuda: cudaEventRecord(end) failed: ${cuda_error(st)}')
	}
	st_sync := C.cudaEventSynchronize(t.end_event)
	if st_sync != 0 {
		return error('cuda: cudaEventSynchronize failed: ${cuda_error(st_sync)}')
	}
	mut ms := f32(0)
	st_elapsed := C.cudaEventElapsedTime(&ms, t.start_event, t.end_event)
	if st_elapsed != 0 {
		return error('cuda: cudaEventElapsedTime failed: ${cuda_error(st_elapsed)}')
	}
	return f64(ms)
}

// release destroys the events. It is safe to call more than once.
pub fn (mut t StreamTimer) release() {
	if !isnil(t.start_event) {
		C.cudaEventDestroy(t.start_event)
		t.start_event = unsafe { nil }
	}
	if !isnil(t.end_event) {
		C.cudaEventDestroy(t.end_event)
		t.end_event = unsafe { nil }
	}
}
