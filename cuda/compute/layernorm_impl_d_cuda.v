// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import vsl.cuda

fn layernorm_cuda_impl_available() bool {
	return true
}

// layernorm_kernel_ready reports whether the LayerNorm PTX module loads on dev.
fn layernorm_kernel_ready(dev &cuda.CudaDevice) bool {
	dev.kernel_function('layernorm', layernorm_ptx, 'vsl_layernorm_block_f64') or { return false }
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
	// Row-width dispatch: one warp per row (row in registers) while cols <= 32*ne, otherwise
	// one block per row with the row staged in shared memory. See cuda/kernels/layernorm.cu.
	mut tn := ''
	mut elem_bytes := 0
	mut max_ne := 0
	$if T is f32 {
		tn = 'f32'
		elem_bytes = 4
		max_ne = 32
	} $else $if T is f64 {
		tn = 'f64'
		elem_bytes = 8
		max_ne = 16
	} $else {
		return error('layernorm_device_cuda: T must be f32 or f64')
	}
	mut ne := 1
	for ne < max_ne && cols > 32 * ne {
		ne <<= 1
	}
	mut px := x
	mut pg := gamma
	mut pb := beta
	mut py := y
	mut r := rows
	mut c := cols
	mut e := eps
	if cols <= 32 * ne {
		f := dev.kernel_function('layernorm', layernorm_ptx, 'vsl_layernorm_warp_${tn}_${ne}')!
		params := [voidptr(&px), voidptr(&pg), voidptr(&pb), voidptr(&py), voidptr(&r), voidptr(&c),
			voidptr(&e)]
		// 4 rows per 128-thread block; cap the grid so each warp loads gamma/beta once and
		// grid-strides over many rows.
		mut grid := (rows + 3) / 4
		if grid > 448 {
			grid = 448
		}
		dev.launch_kernel(f, u32(grid), 128, 0, params)!
		return
	}
	f := dev.kernel_function('layernorm', layernorm_ptx, 'vsl_layernorm_block_${tn}')!
	mut bs := 128
	for bs < 512 && bs * 8 < cols {
		bs <<= 1
	}
	shared := u64(cols) * u64(elem_bytes)
	mut cache := 0
	mut shared_bytes := u32(0)
	if shared <= 48 * 1024 {
		cache = 1
		shared_bytes = u32(shared)
	}
	params := [voidptr(&px), voidptr(&pg), voidptr(&pb), voidptr(&py), voidptr(&r), voidptr(&c),
		voidptr(&e), voidptr(&cache)]
	mut bgrid := rows
	if bgrid > 4096 {
		bgrid = 4096
	}
	dev.launch_kernel(f, u32(bgrid), u32(bs), shared_bytes, params)!
}
