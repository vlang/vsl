// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import vsl.cuda

fn layernorm_cuda_impl_available() bool {
	return true
}

// layernorm_kernel_ready reports whether the LayerNorm PTX module loads on dev.
fn layernorm_kernel_ready(dev &cuda.CudaDevice) bool {
	dev.kernel_function('layernorm', layernorm_ptx, 'vsl_layernorm_f64') or { return false }
	return true
}

// layernorm_device_cuda launches the V-owned LayerNorm kernel on device-resident buffers
// (for example PooledBuffer.ptr values from dev.pool). T is f32 or f64; x and y hold
// rows*cols elements, gamma and beta hold cols elements. The launch is asynchronous on
// dev's stream: call dev.synchronize() before reading y on the host. Pointers must be
// valid device allocations of the stated sizes; they are not checked.
pub fn layernorm_device_cuda[T](dev &cuda.CudaDevice, x voidptr, gamma voidptr, beta voidptr, y voidptr, rows int, cols int, eps f64) ! {
	if rows <= 0 || cols <= 0 {
		return error('layernorm_device_cuda: rows and cols must be positive')
	}
	mut name := ''
	$if T is f32 {
		name = 'vsl_layernorm_f32'
	} $else $if T is f64 {
		name = 'vsl_layernorm_f64'
	} $else {
		return error('layernorm_device_cuda: T must be f32 or f64')
	}
	f := dev.kernel_function('layernorm', layernorm_ptx, name)!
	mut bs := 32
	for bs < 512 && bs < cols {
		bs <<= 1
	}
	mut px := x
	mut pg := gamma
	mut pb := beta
	mut py := y
	mut c := cols
	mut e := eps
	params := [voidptr(&px), voidptr(&pg), voidptr(&pb), voidptr(&py), voidptr(&c), voidptr(&e)]
	dev.launch_kernel(f, u32(rows), u32(bs), u32(bs * 8), params)!
}
