// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

// kernel_function returns the CUfunction for fn_name in the PTX image, loading and caching
// the module on first use. module_key identifies the image (for example 'layernorm'), so each
// PTX image is loaded at most once per device. The returned handle stays valid until
// CudaDevice.release. It fails on an uninitialized device (no stream) or when the driver
// cannot JIT the PTX for this GPU.
pub fn (d &CudaDevice) kernel_function(module_key string, ptx string, fn_name string) !voidptr {
	if isnil(d.stream) || isnil(d.kernel_mu) {
		return error('cuda: kernel_function requires an initialized device')
	}
	mut dm := unsafe { d }
	dm.kernel_mu.lock()
	defer { dm.kernel_mu.unlock() }
	fkey := '${module_key}/${fn_name}'
	if f := dm.kernel_funcs[fkey] {
		return f
	}
	st0 := C.cudaSetDevice(d.device_id)
	if st0 != 0 {
		return error('cuda: cudaSetDevice(${d.device_id}) failed: ${cuda_error(st0)}')
	}
	// Force the runtime primary context to exist and be current for driver-API calls.
	C.cudaFree(unsafe { nil })
	mut modl := dm.kernel_modules[module_key] or { unsafe { nil } }
	if isnil(modl) {
		st := C.cuModuleLoadData(&modl, ptx.str)
		if st != 0 {
			return error('cuda: cuModuleLoadData(${module_key}) failed (status ${st})')
		}
		dm.kernel_modules[module_key] = modl
	}
	mut f := unsafe { nil }
	st2 := C.cuModuleGetFunction(&f, modl, fn_name.str)
	if st2 != 0 {
		return error('cuda: cuModuleGetFunction(${fn_name}) failed (status ${st2})')
	}
	dm.kernel_funcs[fkey] = f
	return f
}

// launch_kernel launches f on the device stream with a 1-D grid and block.
// params holds one pointer per kernel argument, each pointing at that argument's value.
pub fn (d &CudaDevice) launch_kernel(f voidptr, grid_x u32, block_x u32, shared_bytes u32, params []voidptr) ! {
	if isnil(d.stream) {
		return error('cuda: launch_kernel requires an initialized device')
	}
	st := C.cuLaunchKernel(f, grid_x, 1, 1, block_x, 1, 1, shared_bytes, d.stream, params.data,
		unsafe { nil })
	if st != 0 {
		return error('cuda: cuLaunchKernel failed (status ${st})')
	}
}

// unload_kernels unloads every cached kernel module. Called from release.
fn (mut d CudaDevice) unload_kernels() {
	for _, m in d.kernel_modules {
		C.cuModuleUnload(m)
	}
	d.kernel_modules = map[string]voidptr{}
	d.kernel_funcs = map[string]voidptr{}
}
