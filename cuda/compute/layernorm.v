// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import vsl.cuda

// LayerNormOptions configures layernorm_rows_cuda and layernorm_rows_f32_cuda.
pub struct LayerNormOptions {
pub:
	// eps is added to the biased row variance before the square root. Must be >= 0.
	eps f64 = 1e-5
	// allow_cpu_fallback lets the call run on the CPU reference when no GPU kernel is
	// available. When false, the call returns an error instead (strict GPU execution).
	allow_cpu_fallback bool = true
}

// layernorm_cuda_gpu_available reports whether LayerNorm executes on this device's GPU
// through the V-owned CUDA kernel. It is false for non-CUDA builds, uninitialized
// devices, and devices whose driver cannot load the kernel; CUDABackend.supports('layernorm')
// reports this value, so a true result never means a hidden CPU fallback.
pub fn layernorm_cuda_gpu_available(dev &cuda.CudaDevice) bool {
	return layernorm_cuda_impl_available() && !isnil(dev) && !isnil(dev.stream)
		&& layernorm_kernel_ready(dev)
}

fn layernorm_check_shape(fn_name string, n_x int, n_gamma int, n_beta int, rows int, cols int, eps f64) ! {
	if rows <= 0 || cols <= 0 {
		return error('${fn_name}: rows and cols must be positive (got ${rows}x${cols})')
	}
	if i64(rows) * i64(cols) > i64(max_int) {
		return error('${fn_name}: rows*cols overflows int')
	}
	if n_x != rows * cols {
		return error('${fn_name}: input length ${n_x} != rows*cols ${rows * cols}')
	}
	if n_gamma != cols || n_beta != cols {
		return error('${fn_name}: gamma/beta length mismatch (want ${cols})')
	}
	if eps < 0 || eps != eps {
		return error('${fn_name}: eps must be >= 0')
	}
}

// layernorm_rows_cuda normalizes each of `rows` rows of the row-major [rows, cols] matrix x
// over its `cols` elements: y = (x - mean) / sqrt(var + eps) * gamma + beta. gamma and beta
// have length cols. It runs on the GPU when layernorm_cuda_gpu_available(dev) is true; otherwise
// it uses the CPU reference, or returns an error when opts.allow_cpu_fallback is false.
pub fn layernorm_rows_cuda(dev &cuda.CudaDevice, x []f64, gamma []f64, beta []f64, rows int, cols int, opts LayerNormOptions) ![]f64 {
	layernorm_check_shape('layernorm_rows_cuda', x.len, gamma.len, beta.len, rows, cols, opts.eps)!
	if !layernorm_cuda_gpu_available(dev) {
		if !opts.allow_cpu_fallback {
			return error('layernorm_rows_cuda: no CUDA LayerNorm kernel available and CPU fallback is disabled')
		}
		return layernorm_rows_cpu_f64(x, gamma, beta, rows, cols, opts.eps)
	}
	return layernorm_rows_cuda_impl[f64](dev, x, gamma, beta, rows, cols, opts.eps)
}

// layernorm_rows_f32_cuda is the f32 variant of layernorm_rows_cuda. Row math runs in f32
// on the GPU (corrected two-pass, f64 recompute when the row risks f32 overflow) and in f64 on
// the CPU fallback.
pub fn layernorm_rows_f32_cuda(dev &cuda.CudaDevice, x []f32, gamma []f32, beta []f32, rows int, cols int, opts LayerNormOptions) ![]f32 {
	layernorm_check_shape('layernorm_rows_f32_cuda', x.len, gamma.len, beta.len, rows, cols,
		opts.eps)!
	if !layernorm_cuda_gpu_available(dev) {
		if !opts.allow_cpu_fallback {
			return error('layernorm_rows_f32_cuda: no CUDA LayerNorm kernel available and CPU fallback is disabled')
		}
		out := layernorm_rows_cpu_f64(x.map(f64(it)), gamma.map(f64(it)), beta.map(f64(it)), rows,
			cols, opts.eps)!
		return out.map(f32(it))
	}
	return layernorm_rows_cuda_impl[f32](dev, x, gamma, beta, rows, cols, opts.eps)
}

fn layernorm_rows_cuda_impl[T](dev &cuda.CudaDevice, x []T, gamma []T, beta []T, rows int, cols int, eps f64) ![]T {
	mut d_x := gpu_buf_from_pool[T](dev, x.len)!
	defer { d_x.release() }
	mut d_gamma := gpu_buf_from_pool[T](dev, cols)!
	defer { d_gamma.release() }
	mut d_beta := gpu_buf_from_pool[T](dev, cols)!
	defer { d_beta.release() }
	mut d_y := gpu_buf_from_pool[T](dev, x.len)!
	defer { d_y.release() }
	d_x.upload[T](x)!
	d_gamma.upload[T](gamma)!
	d_beta.upload[T](beta)!
	layernorm_device_cuda[T](dev, d_x.ptr, d_gamma.ptr, d_beta.ptr, d_y.ptr, rows, cols, eps)!
	dev.synchronize()!
	mut out := []T{len: x.len}
	d_y.download[T](mut out)!
	return out
}
