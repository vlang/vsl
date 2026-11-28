module main

import math
import time
import vsl.blas
import vsl.la

// Repeatable Strassen-vs-direct matmul comparison for the dispatch threshold
// and backend discussion. Deterministic guard-passing inputs, preallocated
// outputs, two warmups, then seven alternating timed samples per size with
// the median reported, so one path cannot benefit from a warm cache alone.
// This harness is intentionally manual (see benchmarks/README.md): timings
// depend on hardware and system load, so it is not part of any test suite.
// Strassen dispatch is opt-in: without -d vsl_strassen_matmul this compares
// direct BLAS with itself and the speedup line is a 1.0x control.
//
// Run from ~/.vmodules (outside the VSL checkout), e.g.:
//   v -prod -o /tmp/vsl-strassen ./vsl/benchmarks/strassen_matmul_bench.v
//   /tmp/vsl-strassen
// To benchmark the opt-in Strassen path, add -d vsl_strassen_matmul at compile
// time. Report the backend and dispatch lines below plus compiler, thread
// count, and hardware. Measured numbers are in benchmarks/README.md.

fn bench_input(n int, seed int) &la.Matrix[f64] {
	mut m := la.Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			m.set(i, j, f64((i * (seed + 1) + j * (seed * 2 + 3)) % 97) / 100.0)
		}
	}
	return m
}

fn median(mut samples []f64) f64 {
	samples.sort()
	return samples[samples.len / 2]
}

fn main() {
	backend := $if vsl_blas_cblas {
		'CBLAS'
	} $else $if vsl_blas_generic_cblas {
		'generic CBLAS'
	} $else {
		'pure-V SIMD'
	}
	println('backend: ${backend}')
	dispatch := $if vsl_strassen_matmul ? {
		'strassen (opt-in enabled)'
	} $else {
		'direct BLAS (default)'
	}
	println('dispatch: ${dispatch}')
	for n in [128, 256, 512, 1024] {
		a := bench_input(n, 1)
		b := bench_input(n, 2)
		mut c_strassen := la.Matrix.new[f64](n, n)
		mut c_direct := la.Matrix.new[f64](n, n)
		for _ in 0 .. 2 {
			la.matrix_matrix_mul(mut c_strassen, 1.0, a, b)
			blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a.data, n, b.data,
				n, 0.0, mut c_direct.data, n)
		}
		mut strassen_ms := []f64{cap: 7}
		mut direct_ms := []f64{cap: 7}
		for _ in 0 .. 7 {
			mut started := time.sys_mono_now()
			la.matrix_matrix_mul(mut c_strassen, 1.0, a, b)
			strassen_ms << f64(time.sys_mono_now() - started) / 1e6
			started = time.sys_mono_now()
			blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a.data, n, b.data,
				n, 0.0, mut c_direct.data, n)
			direct_ms << f64(time.sys_mono_now() - started) / 1e6
		}
		mut max_diff := 0.0
		for i in 0 .. n * n {
			max_diff = math.max(max_diff, math.abs(c_strassen.data[i] - c_direct.data[i]))
		}
		strassen := median(mut strassen_ms)
		direct := median(mut direct_ms)
		println('n=${n}: strassen=${strassen:.3f} ms direct=${direct:.3f} ms speedup=${direct / strassen:.3f}x max_abs_diff=${max_diff:.3e}')
	}
}
