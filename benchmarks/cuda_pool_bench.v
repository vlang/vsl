// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
// CUDA GPU buffer pool, pinned host transfer, and residency benchmark.
// Compile from ~/.vmodules with:
//   v -no-parallel -cc gcc -prod -d cuda -o ./cuda_pool_bench.bin ./vsl/benchmarks/cuda_pool_bench.v
module main

import math
import os
import time
import vsl.cuda
import vsl.cuda.compute as cuda_compute

fn read_host_rss_kb() u64 {
	status_txt := os.read_file('/proc/self/status') or { return 0 }
	for line in status_txt.split_into_lines() {
		if line.starts_with('VmRSS:') {
			parts := line.fields()
			if parts.len >= 2 {
				return parts[1].u64()
			}
		}
	}
	return 0
}

fn main() {
	mut dev := cuda.get_default_device() or {
		eprintln('CUDA device unavailable: ${err}')
		return
	}
	defer {
		dev.release() or {}
	}
	unpooled_dev := &cuda.CudaDevice{
		device_id: dev.device_id
		name:      dev.name
		handle:    dev.handle
		cublas:    dev.cublas
		cudnn:     dev.cudnn
		stream:    dev.stream
	}

	free_start, total_vram := cuda.device_mem_info(dev.device_id) or { u64(0), u64(0) }
	rss_start := read_host_rss_kb()
	println('VSL CUDA Pool & Zero-Copy Benchmark')
	println('device=${dev.name.trim_right('\x00')},vram_total_mib=${total_vram / (1024 * 1024)},vram_free_start_mib=${free_start / (1024 * 1024)},host_rss_start_kib=${rss_start}')
	println('')

	println('== GEMM Pooled vs Unpooled (f64) ==')
	println('size,iters,unpooled_ms,pooled_ms,speedup,cache_misses,reuse_hits,peak_active_kib,peak_total_kib,vram_delta_kib,checksum')
	for n in [256, 512] {
		bench_gemm_pool(dev, unpooled_dev, n, 50) or {
			eprintln('GEMM bench ${n} failed: ${err}')
			return
		}
	}

	println('')
	println('== Conv2D Pooled vs Unpooled (f64 NCHW) ==')
	println('shape,iters,unpooled_ms,pooled_ms,speedup,cache_misses,reuse_hits,peak_active_kib,peak_total_kib,vram_delta_kib,checksum')
	bench_conv2d_pool(dev, unpooled_dev, 4, 16, 32, 32, 16, 3, 50) or {
		eprintln('Conv2D bench failed: ${err}')
		return
	}

	println('')
	println('== Host <-> Device Transfer Throughput (Pageable Sync vs Pinned Async) ==')
	println('size_mib,iters,pageable_h2d_gbs,pinned_h2d_gbs,pageable_d2h_gbs,pinned_d2h_gbs,host_rss_kib')
	for size_mib in [4, 16] {
		bench_transfers(dev, size_mib, 20) or {
			eprintln('Transfer bench ${size_mib} MiB failed: ${err}')
			return
		}
	}

	println('')
	println('== ResidencyBuffer Zero-Copy Stats ==')
	bench_residency(dev) or {
		eprintln('Residency bench failed: ${err}')
		return
	}
}

fn bench_gemm_pool(dev &cuda.CudaDevice, unpooled_dev &cuda.CudaDevice, n int, iters int) ! {
	mut a := []f64{len: n * n}
	mut b := []f64{len: n * n}
	for i in 0 .. n * n {
		a[i] = f64((i * 13 + 1) % 97) / 97.0
		b[i] = f64((i * 7 + 3) % 89) / 89.0
	}

	// Warmup
	for _ in 0 .. 5 {
		_ = cuda_compute.gemm_cuda(unpooled_dev, a, b, n, n, n)!
	}

	t0 := time.sys_mono_now()
	mut checksum_u := 0.0
	for _ in 0 .. iters {
		c := cuda_compute.gemm_cuda(unpooled_dev, a, b, n, n, n)!
		checksum_u += c[0]
	}
	unpooled_ms := f64(time.sys_mono_now() - t0) / f64(iters) / 1_000_000.0

	dev.clear_pool()
	mut p := unsafe { dev.pool }
	p.reset_stats()
	free_before, _ := cuda.device_mem_info(dev.device_id)!

	// Warmup pooled path (5 runs; first run warms the 3 pool buckets, next 4 stabilize clocks).
	for _ in 0 .. 5 {
		_ = cuda_compute.gemm_cuda(dev, a, b, n, n, n)!
	}
	t1 := time.sys_mono_now()
	mut checksum_p := 0.0
	for _ in 0 .. iters {
		c := cuda_compute.gemm_cuda(dev, a, b, n, n, n)!
		checksum_p += c[0]
	}
	pooled_ms := f64(time.sys_mono_now() - t1) / f64(iters) / 1_000_000.0
	free_after, _ := cuda.device_mem_info(dev.device_id)!
	st := dev.pool_stats()

	assert math.abs(checksum_u - checksum_p) < 1e-6
	vram_delta_kib := if free_before > free_after {
		(free_before - free_after) / 1024
	} else {
		u64(0)
	}
	speedup := unpooled_ms / pooled_ms
	println('${n}x${n},${iters},${unpooled_ms:.3f},${pooled_ms:.3f},${speedup:.2f}x,${st.cache_misses},${st.reuse_hits},${st.peak_active_bytes / 1024},${st.peak_total_bytes / 1024},${vram_delta_kib},${checksum_p:.4f}')
}

fn bench_conv2d_pool(dev &cuda.CudaDevice, unpooled_dev &cuda.CudaDevice, batch int, in_ch int, h int, w int, out_ch int, k int, iters int) ! {
	in_len := batch * in_ch * h * w
	k_len := out_ch * in_ch * k * k
	mut input := []f64{len: in_len}
	mut kernel := []f64{len: k_len}
	for i in 0 .. in_len {
		input[i] = f64((i % 29) + 1) / 31.0
	}
	for i in 0 .. k_len {
		kernel[i] = f64((i % 17) + 1) / 19.0
	}

	for _ in 0 .. 5 {
		_ = cuda_compute.conv2d_cuda(unpooled_dev, input, kernel, batch, h, w, in_ch, out_ch, k, k,
			1, 1)!
	}
	t0 := time.sys_mono_now()
	mut checksum_u := 0.0
	for _ in 0 .. iters {
		out := cuda_compute.conv2d_cuda(unpooled_dev, input, kernel, batch, h, w, in_ch, out_ch,
			k, k, 1, 1)!
		checksum_u += out[0]
	}
	unpooled_ms := f64(time.sys_mono_now() - t0) / f64(iters) / 1_000_000.0

	dev.clear_pool()
	mut p := unsafe { dev.pool }
	p.reset_stats()
	free_before, _ := cuda.device_mem_info(dev.device_id)!

	for _ in 0 .. 5 {
		_ = cuda_compute.conv2d_cuda(dev, input, kernel, batch, h, w, in_ch, out_ch, k, k, 1, 1)!
	}
	t1 := time.sys_mono_now()
	mut checksum_p := 0.0
	for _ in 0 .. iters {
		out := cuda_compute.conv2d_cuda(dev, input, kernel, batch, h, w, in_ch, out_ch, k, k, 1,
			1)!
		checksum_p += out[0]
	}
	pooled_ms := f64(time.sys_mono_now() - t1) / f64(iters) / 1_000_000.0
	free_after, _ := cuda.device_mem_info(dev.device_id)!
	st := dev.pool_stats()

	assert math.abs(checksum_u - checksum_p) < 1e-6
	vram_delta_kib := if free_before > free_after {
		(free_before - free_after) / 1024
	} else {
		u64(0)
	}
	speedup := unpooled_ms / pooled_ms
	shape := '${batch}x${in_ch}x${h}x${w}->${out_ch}x${k}x${k}'
	println('${shape},${iters},${unpooled_ms:.3f},${pooled_ms:.3f},${speedup:.2f}x,${st.cache_misses},${st.reuse_hits},${st.peak_active_bytes / 1024},${st.peak_total_bytes / 1024},${vram_delta_kib},${checksum_p:.4f}')
}

fn bench_transfers(dev &cuda.CudaDevice, size_mib int, iters int) ! {
	bytes := u64(size_mib) * 1024 * 1024
	count_u8 := int(bytes)
	mut host_src := []u8{len: count_u8, init: u8(index & 0xff)}
	mut host_dst := []u8{len: count_u8}

	mut pinned_src := cuda.new_pinned_host_buffer(bytes)!
	defer {
		pinned_src.release() or {}
	}
	mut pinned_dst := cuda.new_pinned_host_buffer(bytes)!
	defer {
		pinned_dst.release() or {}
	}
	pinned_src.write_bytes(host_src)!

	mut p := unsafe { dev.pool }
	mut d_buf := p.acquire(bytes)!
	defer {
		d_buf.release()
	}

	// Warmup
	d_buf.upload_sync(host_src.data, bytes)!
	d_buf.download_sync(host_dst.data, bytes)!
	d_buf.upload_async(pinned_src.ptr, bytes, dev.stream)!
	dev.synchronize()!
	d_buf.download_async(pinned_dst.ptr, bytes, dev.stream)!
	dev.synchronize()!

	t0 := time.sys_mono_now()
	for _ in 0 .. iters {
		d_buf.upload_sync(host_src.data, bytes)!
	}
	pageable_h2d_ns := f64(time.sys_mono_now() - t0) / f64(iters)

	t1 := time.sys_mono_now()
	for _ in 0 .. iters {
		d_buf.upload_async(pinned_src.ptr, bytes, dev.stream)!
		dev.synchronize()!
	}
	pinned_h2d_ns := f64(time.sys_mono_now() - t1) / f64(iters)

	t2 := time.sys_mono_now()
	for _ in 0 .. iters {
		d_buf.download_sync(host_dst.data, bytes)!
	}
	pageable_d2h_ns := f64(time.sys_mono_now() - t2) / f64(iters)

	t3 := time.sys_mono_now()
	for _ in 0 .. iters {
		d_buf.download_async(pinned_dst.ptr, bytes, dev.stream)!
		dev.synchronize()!
	}
	pinned_d2h_ns := f64(time.sys_mono_now() - t3) / f64(iters)

	bytes_f := f64(bytes)
	rss_now := read_host_rss_kb()
	println('${size_mib},${iters},${bytes_f / pageable_h2d_ns:.2f},${bytes_f / pinned_h2d_ns:.2f},${bytes_f / pageable_d2h_ns:.2f},${bytes_f / pinned_d2h_ns:.2f},${rss_now}')
}

fn bench_residency(dev &cuda.CudaDevice) ! {
	data := []f64{len: 1024, init: f64(index)}
	mut rb := cuda.new_residency_buffer(dev, u64(data.len) * sizeof(f64), true)!
	defer {
		rb.release() or {}
	}
	rb.set_host_f64(data)!
	for _ in 0 .. 10 {
		_ = rb.to_device()!
	}
	for _ in 0 .. 10 {
		_ = rb.to_host_f64()!
	}
	println('residency_to_device_calls=${rb.to_device_calls},residency_to_host_calls=${rb.to_host_calls},residency_skipped_transfers=${rb.skipped_transfers}')
}
