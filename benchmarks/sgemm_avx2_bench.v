module main

import time
import vsl.blas

fn bench_sgemm_case(label string, trans_a blas.Transpose, trans_b blas.Transpose, n int, warmups int, iterations int) {
	mut a := []f32{len: n * n}
	mut b := []f32{len: n * n}
	for i in 0 .. n * n {
		a[i] = f32((i * 17) % 101) / 101.0
		b[i] = f32((i * 13) % 97) / 97.0
	}
	mut c := []f32{len: n * n}
	for _ in 0 .. warmups {
		blas.sgemm(trans_a, trans_b, n, n, n, 1, a, n, b, n, 0, mut c, n)
	}
	mut samples := []f64{cap: iterations}
	for _ in 0 .. iterations {
		started := time.sys_mono_now()
		blas.sgemm(trans_a, trans_b, n, n, n, 1, a, n, b, n, 0, mut c, n)
		samples << f64(time.sys_mono_now() - started) / 1_000_000.0
	}
	samples.sort()
	mut sum_ms := 0.0
	for s in samples {
		sum_ms += s
	}
	mean_ms := sum_ms / f64(iterations)
	median_ms := samples[iterations / 2]
	gflops := (2.0 * f64(n) * f64(n) * f64(n)) / (median_ms * 1_000_000.0)
	checksum := c[n * n / 2]
	println('${label},${n}x${n},${blas.sgemm_backend()},${mean_ms:.3f},${median_ms:.3f},${gflops:.2f},${checksum:.6f}')
}

fn main() {
	println('case,shape,backend,mean_ms,median_ms,gflops,checksum')
	for n in [128, 192, 256, 512, 1024] {
		iters := if n >= 1024 {
			5
		} else if n >= 512 {
			15
		} else {
			31
		}
		bench_sgemm_case('NN', .no_trans, .no_trans, n, 3, iters)
	}
	for mode in [
		['NT', 'no_trans', 'trans'],
		['TN', 'trans', 'no_trans'],
		['TT', 'trans', 'trans'],
	] {
		ta := if mode[1] == 'trans' { blas.Transpose.trans } else { blas.Transpose.no_trans }
		tb := if mode[2] == 'trans' { blas.Transpose.trans } else { blas.Transpose.no_trans }
		bench_sgemm_case(mode[0], ta, tb, 512, 3, 15)
	}
}
