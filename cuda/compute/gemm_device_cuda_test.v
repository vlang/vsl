module compute

import math
import os
import vsl.cuda

// Runs only with VSL_TEST_CUDA=1 and a CUDA build (-d cuda), like the other GPU tests.
fn test_gemm_device_cuda_matches_row_major_cpu_reference_and_reports_versions() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	m, n, k := 3, 2, 4
	a := []f64{len: m * k, init: f64(index + 1)}
	b := []f64{len: k * n, init: f64(index % 5) - 1.0}
	mut cpu := []f64{len: m * n}
	for i in 0 .. m {
		for j in 0 .. n {
			for p in 0 .. k {
				cpu[i * n + j] += a[i * k + p] * b[p * n + j]
			}
		}
	}
	mut pool := unsafe { dev.pool }
	mut d_a := pool.acquire(u64(a.len) * 8)!
	mut d_b := pool.acquire(u64(b.len) * 8)!
	mut d_c := pool.acquire(u64(m * n) * 8)!
	defer {
		d_a.release()
		d_b.release()
		d_c.release()
	}
	d_a.upload_sync(a.data, u64(a.len) * 8)!
	d_b.upload_sync(b.data, u64(b.len) * 8)!
	mut timer := cuda.new_stream_timer()!
	defer {
		timer.release()
	}
	timer.begin(dev)!
	gemm_device_cuda(dev, d_a.ptr, d_b.ptr, d_c.ptr, m, n, k)!
	elapsed_ms := timer.end(dev)!
	assert elapsed_ms >= 0.0
	mut gpu := []f64{len: m * n}
	d_c.download_sync(gpu.data, u64(gpu.len) * 8)!
	for i in 0 .. gpu.len {
		assert math.abs(gpu[i] - cpu[i]) < 1e-10, 'device gemm mismatch at ${i}'
	}
	info := dev.runtime_info()!
	assert info.runtime_version > 0
	assert info.cublas_version > 0
}

// gemm_cuda and gemv_cuda take row-major host arrays and must not need any host-side layout
// conversion: non-square shapes catch a swapped operand or leading dimension.
fn test_gemm_and_gemv_cuda_row_major_non_square_match_cpu() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	m, n, k := 5, 3, 7
	a := []f64{len: m * k, init: f64(index % 11) * 0.5 - 1.0}
	b := []f64{len: k * n, init: f64(index % 7) - 2.0}
	x := []f64{len: k, init: f64(index + 1) * 0.25}
	mut c_cpu := []f64{len: m * n}
	mut y_cpu := []f64{len: m}
	for i in 0 .. m {
		for j in 0 .. n {
			for p in 0 .. k {
				c_cpu[i * n + j] += a[i * k + p] * b[p * n + j]
			}
		}
		for p in 0 .. k {
			y_cpu[i] += a[i * k + p] * x[p]
		}
	}
	c_gpu := gemm_cuda(dev, a, b, m, n, k)!
	assert c_gpu.len == m * n
	for i, v in c_gpu {
		assert math.abs(v - c_cpu[i]) < 1e-12
	}
	y_gpu := gemv_cuda(dev, a, x, m, k)!
	assert y_gpu.len == m
	for i, v in y_gpu {
		assert math.abs(v - y_cpu[i]) < 1e-12
	}
	gemm_cuda(dev, a, b, m, n, k + 1) or { return }
	assert false
}
