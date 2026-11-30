// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import math
import os
import vsl.cuda

fn test_cuda_compute_ops_reuse_device_pool_over_20_iterations() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	mut dev := cuda.get_default_device()!
	defer {
		dev.release() or {}
	}

	// 1. GEMM 20 iterations: warm up iteration 0, then 0 extra cache misses on iterations 1..19.
	a := [f64(1), 2, 3, 4, 5, 6]
	b := [f64(7), 8, 9, 10, 11, 12]
	mut first_misses := u64(0)
	for iter in 0 .. 20 {
		c := gemm_cuda(dev, a, b, 2, 2, 3)!
		assert math.abs(c[0] - 58.0) < 1e-10
		assert math.abs(c[3] - 154.0) < 1e-10
		st := dev.pool_stats()
		if iter == 0 {
			first_misses = st.cache_misses
			assert first_misses == 3
		} else {
			assert st.cache_misses == first_misses, 'GEMM incurred unexpected cache miss at iter ${iter}'
		}
	}
	assert dev.pool_stats().reuse_hits == u64(19 * 3)
	assert dev.pool_stats().active_bytes == 0

	// 2. ReLU 20 iterations: 0 extra cache misses on iterations 1..19 (reuses bucket 0!).
	x := [f64(-1), 2, -3, 4]
	misses_before_relu := dev.pool_stats().cache_misses
	hits_before_relu := dev.pool_stats().reuse_hits
	for _ in 0 .. 20 {
		r := relu_cuda(dev, x)!
		assert r == [0.0, 2.0, 0.0, 4.0]
	}
	st_relu := dev.pool_stats()
	assert st_relu.cache_misses == misses_before_relu
	assert st_relu.reuse_hits == hits_before_relu + u64(20 * 2)

	// 3. Conv2D 20 iterations: steady-state 0 extra misses after first conv2d call.
	input := [f64(1), 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
	kernel := [f64(1), 0, 0, 0, 0, 1, 0, 0, 0]
	mut conv_misses_after_first := u64(0)
	for iter in 0 .. 20 {
		out := conv2d_cuda(dev, input, kernel, 1, 4, 4, 1, 1, 3, 3, 1, 1)!
		assert out.len == 16
		st_conv := dev.pool_stats()
		if iter == 0 {
			conv_misses_after_first = st_conv.cache_misses
		} else {
			assert st_conv.cache_misses == conv_misses_after_first, 'conv2d incurred extra miss at iter ${iter}'
		}
	}
	assert dev.pool_stats().active_bytes == 0
}

fn test_gpu_buf_f64_from_pool_reuses_device_pool() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	mut dev := cuda.get_default_device()!
	defer {
		dev.release() or {}
	}

	mut buf := gpu_buf_f64_from_pool(dev, 16)!
	buf.upload([f64(1), 2, 3, 4])!
	mut out := []f64{len: 4}
	buf.download(mut out)!
	assert out == [f64(1), 2, 3, 4]
	buf.release()

	st_after_first := dev.pool_stats()
	assert st_after_first.cache_misses == 1
	assert st_after_first.active_bytes == 0

	mut buf2 := gpu_buf_f64_from_pool(dev, 16)!
	buf2.ensure(32)!
	buf2.release()
	assert dev.pool_stats().reuse_hits >= 1
	assert dev.pool_stats().active_bytes == 0
}
