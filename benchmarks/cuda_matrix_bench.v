// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
// CUDA benchmark variants for the VSL benchmark matrix (vlang-science/vsl#528).
//
// Each case separates allocation, host-to-device transfer, warm-up, kernel time (CUDA
// events on the device stream), device-to-host transfer and the pooled end-to-end API
// call, validates the GPU output against the pure-V CPU reference, and prints one
// `VSLBENCH {json}` line per implementation. A missing GPU or driver produces
// `skipped` records with the reason; nothing is measured then.
//
// Compile with the aggregator (benchmarks/run_matrix.py) or by hand:
//   v -no-parallel -cc gcc -prod -d cuda -o cuda_matrix_bench ./vsl/benchmarks/cuda_matrix_bench.v
module main

import math
import os
import time
import vsl.benchmarks.util as bu
import vsl.blas
import vsl.cuda
import vsl.cuda.compute as cc

const suite = 'cuda'
const warmups = 3
const gemm_sizes = [256, 512, 1024]
const layernorm_shapes = [[4096, 768], [16384, 1024]]
const layernorm_eps = 1e-5
const transfer_reps = 5
const e2e_reps = 15

fn main() {
	quick := os.getenv('VSL_BENCH_QUICK') == '1'
	sizes := if quick { [256, 512] } else { gemm_sizes }
	shapes := if quick { [[4096, 768]] } else { layernorm_shapes }
	mut dev := cuda.get_default_device() or {
		skip_all('no CUDA device available: ${err}', sizes, shapes)
		return
	}
	defer {
		dev.release() or {}
	}
	info := dev.runtime_info() or {
		skip_all('CUDA version query failed: ${err}', sizes, shapes)
		return
	}
	free_bytes, total_bytes := cuda.device_mem_info(dev.device_id) or { u64(0), u64(0) }
	for n in sizes {
		bench_gemm(dev, info, n, free_bytes, total_bytes) or {
			mut r := bu.skipped_record(suite, 'gemm_f64_${n}', 'vsl-cuda', 'gemm failed: ${err}')
			r.emit()
		}
	}
	for shape in shapes {
		bench_layernorm[f64](dev, info, shape[0], shape[1], 'f64', 1e-10)
		bench_layernorm[f32](dev, info, shape[0], shape[1], 'f32', 2e-4)
	}
}

fn skip_all(reason string, sizes []int, shapes [][]int) {
	for n in sizes {
		bu.skipped_record(suite, 'gemm_f64_${n}', 'vsl-cuda', reason).emit()
	}
	for shape in shapes {
		for dtype in ['f64', 'f32'] {
			bu.skipped_record(suite, 'layernorm_${dtype}_${shape[0]}x${shape[1]}', 'vsl-cuda',
				reason).emit()
		}
	}
}

fn fmt_cuda_version(v int) string {
	return '${v / 1000}.${(v % 1000) / 10}'
}

fn fmt_lib_version(v int) string {
	// cuBLAS and cuDNN encode major*10000 + minor*100 + patch (cuBLAS 13 uses the same scheme).
	if v >= 10000 {
		return '${v / 10000}.${(v % 10000) / 100}.${v % 100}'
	}
	return '${v / 1000}.${(v % 1000) / 100}.${v % 100}'
}

fn describe(mut r bu.Record, info cuda.RuntimeInfo, free_bytes u64, total_bytes u64) {
	r.set_str('device', 'cuda')
	r.set_str('device_name', info.device_name)
	r.set_str('cuda_runtime_version', fmt_cuda_version(info.runtime_version))
	r.set_str('cuda_driver_version_supported', fmt_cuda_version(info.driver_version))
	r.set_str('cublas_version', fmt_lib_version(info.cublas_version))
	r.set_str('cudnn_version', fmt_lib_version(info.cudnn_version))
	r.set_num('vram_total_mib', f64(total_bytes / (1024 * 1024)))
	r.set_num('vram_free_start_mib', f64(free_bytes / (1024 * 1024)))
}

fn cpu_backend() string {
	return $if vsl_blas_cblas {
		'openblas-cblas'
	} $else $if vsl_blas_generic_cblas {
		'generic-cblas'
	} $else {
		'pure-v'
	}
}

fn now_ms() f64 {
	return f64(time.sys_mono_now()) / 1_000_000.0
}

fn gemm_inputs(n int) ([]f64, []f64) {
	mut a := []f64{len: n * n}
	mut b := []f64{len: n * n}
	for i in 0 .. n {
		for j in 0 .. n {
			a[i * n + j] = f64((i + j) % 7) * 0.01
			b[i * n + j] = f64((i * j) % 5) * 0.02
		}
	}
	return a, b
}

fn max_abs_diff(x []f64, y []f64) f64 {
	mut worst := 0.0
	for i in 0 .. x.len {
		d := math.abs(x[i] - y[i])
		if d > worst || math.is_nan(d) {
			worst = d
		}
	}
	return worst
}

fn checksum(x []f64) f64 {
	mut s := 0.0
	for i, v in x {
		s += v * f64(i % 13 + 1)
	}
	return s
}

fn bench_gemm(dev &cuda.CudaDevice, info cuda.RuntimeInfo, n int, free_bytes u64, total_bytes u64) ! {
	case_id := 'gemm_f64_${n}'
	a, b := gemm_inputs(n)
	bytes := u64(n) * u64(n) * 8
	cpu_iters := if n >= 1024 { 3 } else { 5 }
	mut cpu_c := []f64{len: n * n}
	mut cpu_samples := []f64{}
	for it in 0 .. cpu_iters + 1 {
		t0 := now_ms()
		blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a, n, b, n, 0.0, mut cpu_c, n)
		if it > 0 {
			cpu_samples << now_ms() - t0
		}
	}
	cpu_stats := bu.summarize_samples(cpu_samples)
	mut cpu := bu.new_record(suite, case_id, 'vsl-cpu')
	cpu.set_str('op', 'gemm')
	cpu.set_str('dtype', 'f64')
	cpu.set_str('shape', '${n}x${n}x${n}')
	cpu.set_str('device', 'cpu')
	cpu.set_str('backend', cpu_backend())
	cpu.set_stats(cpu_stats)
	cpu.set_num('gflops', bu.gflops_gemm_ms(n, n, n, cpu_stats.median))
	cpu.set_num('checksum', checksum(cpu_c))
	cpu.set_vec('check_checksum', [checksum(cpu_c)])
	cpu.set_num('check_tol_rel', 1e-9)
	cpu.emit()

	// Allocation: cold (cudaMalloc) vs pooled reuse.
	dev.clear_pool()
	mut pool := unsafe { dev.pool }
	t_alloc := now_ms()
	mut d_a := pool.acquire(bytes)!
	mut d_b := pool.acquire(bytes)!
	mut d_c := pool.acquire(bytes)!
	alloc_cold_ms := now_ms() - t_alloc
	d_a.release()
	d_b.release()
	d_c.release()
	t_alloc2 := now_ms()
	d_a = pool.acquire(bytes)!
	d_b = pool.acquire(bytes)!
	d_c = pool.acquire(bytes)!
	alloc_pooled_ms := now_ms() - t_alloc2
	defer {
		d_a.release()
		d_b.release()
		d_c.release()
	}

	// Host-to-device transfer (pageable memory, synchronous), first call excluded.
	d_a.upload_sync(a.data, bytes)!
	d_b.upload_sync(b.data, bytes)!
	mut h2d_samples := []f64{}
	for _ in 0 .. transfer_reps {
		t0 := now_ms()
		d_a.upload_sync(a.data, bytes)!
		d_b.upload_sync(b.data, bytes)!
		h2d_samples << now_ms() - t0
	}

	// Warm-up: the first launch carries cuBLAS lazy initialization; it is reported, not timed.
	t_warm := now_ms()
	cc.gemm_device_cuda(dev, d_a.ptr, d_b.ptr, d_c.ptr, n, n, n)!
	dev.synchronize()!
	warmup_first_ms := now_ms() - t_warm
	for _ in 1 .. warmups {
		cc.gemm_device_cuda(dev, d_a.ptr, d_b.ptr, d_c.ptr, n, n, n)!
	}
	dev.synchronize()!

	// Steady-state kernel time with CUDA events.
	mut timer := cuda.new_stream_timer()!
	defer {
		timer.release()
	}
	kernel_iters := 20
	mut kernel_samples := []f64{}
	for _ in 0 .. kernel_iters {
		timer.begin(dev)!
		cc.gemm_device_cuda(dev, d_a.ptr, d_b.ptr, d_c.ptr, n, n, n)!
		kernel_samples << timer.end(dev)!
	}

	// Device-to-host transfer and validation against the CPU reference.
	mut gpu_c := []f64{len: n * n}
	d_c.download_sync(gpu_c.data, bytes)!
	mut d2h_samples := []f64{}
	for _ in 0 .. transfer_reps {
		t0 := now_ms()
		d_c.download_sync(gpu_c.data, bytes)!
		d2h_samples << now_ms() - t0
	}
	max_err := max_abs_diff(gpu_c, cpu_c)
	ref_scale := math.max(1.0, max_abs_diff(cpu_c, []f64{len: cpu_c.len}))
	rel_err := max_err / ref_scale

	// Pooled end-to-end public API call (layout conversion + transfers + kernel).
	_ = cc.gemm_cuda(dev, a, b, n, n, n)!
	mut e2e_samples := []f64{}
	mut api_c := []f64{}
	for _ in 0 .. e2e_reps {
		// Collect garbage outside the timed region so GC pauses (about 13 ms each) do not
		// land in a few samples and inflate the spread relative to min/median.
		gc_collect()
		t0 := now_ms()
		api_c = cc.gemm_cuda(dev, a, b, n, n, n)!
		e2e_samples << now_ms() - t0
	}
	api_err := max_abs_diff(api_c, cpu_c)

	kernel_stats := bu.summarize_samples(kernel_samples)
	tol := 1e-9
	mut r := bu.new_record(suite, case_id, 'vsl-cuda')
	describe(mut r, info, free_bytes, total_bytes)
	r.set_str('op', 'gemm')
	r.set_str('dtype', 'f64')
	r.set_str('precision', 'f64 (cublasDgemm)')
	r.set_str('shape', '${n}x${n}x${n}')
	r.set_str('backend', 'cublas')
	r.set_str('timing_method', 'median_ms is steady-state kernel time from CUDA events on resident buffers')
	r.set_stats(kernel_stats)
	r.set_num('gflops', bu.gflops_gemm_ms(n, n, n, kernel_stats.median))
	r.set_num('alloc_cold_ms', alloc_cold_ms)
	r.set_num('alloc_pooled_ms', alloc_pooled_ms)
	r.set_num('h2d_ms', bu.summarize_samples(h2d_samples).median)
	r.set_num('warmup_first_launch_ms', warmup_first_ms)
	r.set_num('warmup_launches', f64(warmups))
	r.set_num('d2h_ms', bu.summarize_samples(d2h_samples).median)
	r.set_num('resident_total_ms', bu.summarize_samples(h2d_samples).median +
		kernel_stats.median + bu.summarize_samples(d2h_samples).median)
	r.set_num('end_to_end_ms', bu.summarize_samples(e2e_samples).median)
	r.set_num('end_to_end_min_ms', bu.summarize_samples(e2e_samples).min)
	r.set_num('end_to_end_stddev_ms', bu.summarize_samples(e2e_samples).stddev)
	r.set_num('end_to_end_reps', f64(e2e_reps))
	r.set_num('checksum', checksum(gpu_c))
	r.set_vec('check_checksum', [checksum(gpu_c)])
	r.set_num('check_tol_rel', 1e-9)
	r.set_num('max_abs_error', math.max(max_err, api_err))
	r.set_num('max_rel_error', rel_err)
	r.set_num('tolerance_rel', tol)
	r.set_str('correctness_status', if rel_err <= tol && api_err / ref_scale <= tol {
		'pass'
	} else {
		'fail'
	})
	r.emit()
}

fn from_f64[T](x []f64) []T {
	mut out := []T{len: x.len}
	for i, v in x {
		out[i] = T(v)
	}
	return out
}

fn to_f64[T](x []T) []f64 {
	mut out := []f64{len: x.len}
	for i, v in x {
		out[i] = f64(v)
	}
	return out
}

fn layernorm_inputs(rows int, cols int) ([]f64, []f64, []f64) {
	mut x := []f64{len: rows * cols}
	for i in 0 .. rows {
		for j in 0 .. cols {
			x[i * cols + j] = f64((i * 31 + j * 17) % 101) / 50.0 - 1.0 + f64(i % 5) * 0.25
		}
	}
	mut gamma := []f64{len: cols}
	mut beta := []f64{len: cols}
	for j in 0 .. cols {
		gamma[j] = 0.5 + f64(j % 7) * 0.1
		beta[j] = f64(j % 3) * 0.05 - 0.05
	}
	return x, gamma, beta
}

// layernorm_cpu is the pure-V CPU reference (biased variance, f64 accumulation).
fn layernorm_cpu(x []f64, gamma []f64, beta []f64, rows int, cols int, eps f64, mut y []f64) {
	for i in 0 .. rows {
		base := i * cols
		mut mean := 0.0
		for j in 0 .. cols {
			mean += x[base + j]
		}
		mean /= f64(cols)
		mut variance := 0.0
		for j in 0 .. cols {
			d := x[base + j] - mean
			variance += d * d
		}
		variance /= f64(cols)
		inv := 1.0 / math.sqrt(variance + eps)
		for j in 0 .. cols {
			y[base + j] = (x[base + j] - mean) * inv * gamma[j] + beta[j]
		}
	}
}

fn bench_layernorm[T](dev &cuda.CudaDevice, info cuda.RuntimeInfo, rows int, cols int, dtype string, tol f64) {
	bench_layernorm_inner[T](dev, info, rows, cols, dtype, tol) or {
		bu.skipped_record(suite, 'layernorm_${dtype}_${rows}x${cols}', 'vsl-cuda', 'layernorm failed: ${err}').emit()
	}
}

fn bench_layernorm_inner[T](dev &cuda.CudaDevice, info cuda.RuntimeInfo, rows int, cols int, dtype string, tol f64) ! {
	case_id := 'layernorm_${dtype}_${rows}x${cols}'
	if !cc.layernorm_cuda_gpu_available(dev) {
		// Never label the CPU fallback as a GPU measurement.
		bu.skipped_record(suite, case_id, 'vsl-cuda', 'V-owned CUDA LayerNorm kernel unavailable on this device/driver').emit()
		return
	}
	free_bytes, total_bytes := cuda.device_mem_info(dev.device_id)!
	x64, g64, b64 := layernorm_inputs(rows, cols)
	// Quantize the inputs to T first so the CPU reference sees exactly what the GPU sees.
	x := from_f64[T](x64)
	gamma := from_f64[T](g64)
	beta := from_f64[T](b64)
	xr := to_f64[T](x)
	gr := to_f64[T](gamma)
	br := to_f64[T](beta)
	mut cpu_y := []f64{len: rows * cols}
	mut cpu_samples := []f64{}
	for it in 0 .. 4 {
		t0 := now_ms()
		layernorm_cpu(xr, gr, br, rows, cols, layernorm_eps, mut cpu_y)
		if it > 0 {
			cpu_samples << now_ms() - t0
		}
	}
	cpu_stats := bu.summarize_samples(cpu_samples)
	mut cpu := bu.new_record(suite, case_id, 'vsl-cpu')
	cpu.set_str('op', 'layernorm')
	cpu.set_str('dtype', dtype)
	cpu.set_str('shape', '${rows}x${cols}')
	cpu.set_str('device', 'cpu')
	cpu.set_str('backend', 'pure-v')
	cpu.set_stats(cpu_stats)
	cpu.set_num('checksum', checksum(cpu_y))
	cpu.set_vec('check_checksum', [checksum(cpu_y)])
	cpu.set_num('check_tol_rel', if dtype == 'f32' { 1e-5 } else { 1e-9 })
	cpu.emit()

	elem := u64(sizeof(T))
	x_bytes := u64(rows) * u64(cols) * elem
	c_bytes := u64(cols) * elem
	dev.clear_pool()
	mut pool := unsafe { dev.pool }
	t_alloc := now_ms()
	mut d_x := pool.acquire(x_bytes)!
	mut d_g := pool.acquire(c_bytes)!
	mut d_b := pool.acquire(c_bytes)!
	mut d_y := pool.acquire(x_bytes)!
	alloc_cold_ms := now_ms() - t_alloc
	d_x.release()
	d_g.release()
	d_b.release()
	d_y.release()
	t_alloc2 := now_ms()
	d_x = pool.acquire(x_bytes)!
	d_g = pool.acquire(c_bytes)!
	d_b = pool.acquire(c_bytes)!
	d_y = pool.acquire(x_bytes)!
	alloc_pooled_ms := now_ms() - t_alloc2
	defer {
		d_x.release()
		d_g.release()
		d_b.release()
		d_y.release()
	}
	d_x.upload_sync(x.data, x_bytes)!
	d_g.upload_sync(gamma.data, c_bytes)!
	d_b.upload_sync(beta.data, c_bytes)!
	mut h2d_samples := []f64{}
	for _ in 0 .. transfer_reps {
		t0 := now_ms()
		d_x.upload_sync(x.data, x_bytes)!
		d_g.upload_sync(gamma.data, c_bytes)!
		d_b.upload_sync(beta.data, c_bytes)!
		h2d_samples << now_ms() - t0
	}
	t_warm := now_ms()
	cc.layernorm_device_cuda[T](dev, d_x.ptr, d_g.ptr, d_b.ptr, d_y.ptr, rows, cols, layernorm_eps)!
	dev.synchronize()!
	warmup_first_ms := now_ms() - t_warm
	for _ in 1 .. warmups {
		cc.layernorm_device_cuda[T](dev, d_x.ptr, d_g.ptr, d_b.ptr, d_y.ptr, rows, cols,
			layernorm_eps)!
	}
	dev.synchronize()!
	mut timer := cuda.new_stream_timer()!
	defer {
		timer.release()
	}
	mut kernel_samples := []f64{}
	for _ in 0 .. 20 {
		timer.begin(dev)!
		cc.layernorm_device_cuda[T](dev, d_x.ptr, d_g.ptr, d_b.ptr, d_y.ptr, rows, cols,
			layernorm_eps)!
		kernel_samples << timer.end(dev)!
	}
	mut gpu_y := []T{len: rows * cols}
	mut d2h_samples := []f64{}
	d_y.download_sync(gpu_y.data, x_bytes)!
	for _ in 0 .. transfer_reps {
		t0 := now_ms()
		d_y.download_sync(gpu_y.data, x_bytes)!
		d2h_samples << now_ms() - t0
	}
	gpu_y64 := to_f64[T](gpu_y)
	max_err := max_abs_diff(gpu_y64, cpu_y)

	opts := cc.LayerNormOptions{
		eps:                layernorm_eps
		allow_cpu_fallback: false
	}
	mut e2e_samples := []f64{}
	mut api_y := []f64{}
	for it in 0 .. e2e_reps + 1 {
		gc_collect() // keep GC pauses out of the timed region (see the GEMM loop)
		t0 := now_ms()
		$if T is f32 {
			out := cc.layernorm_rows_f32_cuda(dev, x, gamma, beta, rows, cols, opts)!
			api_y = out.map(f64(it))
		} $else {
			api_y = cc.layernorm_rows_cuda(dev, x, gamma, beta, rows, cols, opts)!
		}
		if it > 0 {
			e2e_samples << now_ms() - t0
		}
	}
	api_err := max_abs_diff(api_y, cpu_y)

	kernel_stats := bu.summarize_samples(kernel_samples)
	h2d := bu.summarize_samples(h2d_samples).median
	d2h := bu.summarize_samples(d2h_samples).median
	mut r := bu.new_record(suite, case_id, 'vsl-cuda')
	describe(mut r, info, free_bytes, total_bytes)
	r.set_str('op', 'layernorm')
	r.set_str('dtype', dtype)
	r.set_str('precision', if dtype == 'f64' {
		'f64'
	} else {
		'f32 (f32 row math, f64 cross-lane fallback on overflow risk)'
	})
	r.set_str('shape', '${rows}x${cols}')
	r.set_str('backend', 'v-owned-ptx-kernel')
	r.set_str('timing_method', 'median_ms is steady-state kernel time from CUDA events on resident buffers')
	r.set_stats(kernel_stats)
	r.set_num('alloc_cold_ms', alloc_cold_ms)
	r.set_num('alloc_pooled_ms', alloc_pooled_ms)
	r.set_num('h2d_ms', h2d)
	r.set_num('warmup_first_launch_ms', warmup_first_ms)
	r.set_num('warmup_launches', f64(warmups))
	r.set_num('d2h_ms', d2h)
	r.set_num('resident_total_ms', h2d + kernel_stats.median + d2h)
	r.set_num('end_to_end_ms', bu.summarize_samples(e2e_samples).median)
	r.set_num('end_to_end_min_ms', bu.summarize_samples(e2e_samples).min)
	r.set_num('end_to_end_stddev_ms', bu.summarize_samples(e2e_samples).stddev)
	r.set_num('end_to_end_reps', f64(e2e_reps))
	r.set_num('checksum', checksum(gpu_y64))
	r.set_vec('check_checksum', [checksum(gpu_y64)])
	r.set_num('check_tol_rel', if dtype == 'f32' { 1e-5 } else { 1e-9 })
	r.set_num('max_abs_error', math.max(max_err, api_err))
	r.set_num('tolerance_abs', tol)
	r.set_str('correctness_status', if max_err <= tol && api_err <= tol { 'pass' } else { 'fail' })
	r.emit()
}
