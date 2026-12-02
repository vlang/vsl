// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
// Benchmarks the V-owned CUDA LayerNorm kernel against the CPU reference, separating
// kernel time from host<->device transfer time.
//
// It needs the CUDA Toolkit, and a build with `-d cuda`; without it, it only says so.
//
// Run with: v -d cuda -prod run cuda/examples/layernorm_bench.v
$if cuda ? {
	import time
	import vsl.cuda
	import vsl.cuda.compute

	fn avg_ms(iters int, f fn () !) !f64 {
		f()! // warm-up
		sw := time.new_stopwatch()
		for _ in 0 .. iters {
			f()!
		}
		return f64(sw.elapsed().nanoseconds()) / 1e6 / f64(iters)
	}

	fn run_layernorm_bench() ! {
		mut dev := cuda.get_default_device()!
		defer {
			dev.release() or {}
		}
		cpu_dev := &cuda.CudaDevice{}
		println('device: ${dev.name.trim_right('\0')}  gpu_layernorm=${compute.layernorm_cuda_gpu_available(dev)}')
		println('rows x cols | dtype | cpu ms | gpu e2e ms | gpu kernel ms | transfer ms | kernel speedup | e2e speedup')
		for shape in [[4096, 768], [2048, 1024], [512, 4096], [16384, 256]] {
			rows, cols := shape[0], shape[1]
			n := rows * cols
			x := []f32{len: n, init: f32(index % 97) * 0.1 - 4.0}
			gamma := []f32{len: cols, init: 1.0 + f32(index % 3) * 0.1}
			beta := []f32{len: cols, init: f32(index % 5) * 0.01}
			opts := compute.LayerNormOptions{}
			cpu_ms := avg_ms(5, fn [cpu_dev, x, gamma, beta, rows, cols, opts] () ! {
				compute.layernorm_rows_f32_cuda(cpu_dev, x, gamma, beta, rows, cols, opts)!
			})!
			e2e_ms := avg_ms(50, fn [dev, x, gamma, beta, rows, cols, opts] () ! {
				compute.layernorm_rows_f32_cuda(dev, x, gamma, beta, rows, cols, opts)!
			})!
			mut p := unsafe { dev.pool }
			mut d_x := p.acquire(u64(n * 4))!
			mut d_g := p.acquire(u64(cols * 4))!
			mut d_b := p.acquire(u64(cols * 4))!
			mut d_y := p.acquire(u64(n * 4))!
			d_x.upload_sync(x.data, u64(n * 4))!
			d_g.upload_sync(gamma.data, u64(cols * 4))!
			d_b.upload_sync(beta.data, u64(cols * 4))!
			kern_ms := avg_ms(200, fn [dev, d_x, d_g, d_b, d_y, rows, cols] () ! {
				compute.layernorm_device_cuda[f32](dev, d_x.ptr, d_g.ptr, d_b.ptr, d_y.ptr, rows,
					cols, 1e-5)!
				dev.synchronize()!
			})!
			mut out := []f32{len: n}
			xfer_ms := avg_ms(50, fn [d_x, d_y, x, mut out, n] () ! {
				d_x.upload_sync(x.data, u64(n * 4))!
				d_y.download_sync(out.data, u64(n * 4))!
			})!
			d_x.release()
			d_g.release()
			d_b.release()
			d_y.release()
			println('${rows}x${cols} | f32 | ${cpu_ms:.3} | ${e2e_ms:.3} | ${kern_ms:.4} | ${xfer_ms:.3} | ${cpu_ms / kern_ms:.1}x | ${cpu_ms / e2e_ms:.1}x')
		}
	}
}

fn main() {
	$if cuda ? {
		run_layernorm_bench()!
	} $else {
		eprintln('layernorm_bench needs a CUDA build: v -d cuda -prod run cuda/examples/layernorm_bench.v')
	}
}
