module main

import math
import time
import vsl.la
import vsl.lapack.lapack64

// Matched SVD benchmark: pure-V lapack64.dgesvd (QR iteration) and
// lapack64.dgesdd (divide and conquer) vs numpy.linalg.svd (OpenBLAS dgesdd) on
// the same deterministic square fixtures (see svd_baseline.py). The one-sided
// Jacobi path behind la.rank is reported for reference.

const fixture_seed = u64(20261130)
const sizes = [16, 32, 64, 128, 256, 512]

struct Fixture {
mut:
	state u64 = fixture_seed
}

fn next_u64(mut fixture Fixture) u64 {
	fixture.state += 0x9e3779b97f4a7c15
	mut z := fixture.state
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ^ (z >> 27)) * 0x94d049bb133111eb
	return z ^ (z >> 31)
}

fn next_uniform(mut fixture Fixture) f64 {
	return f64(next_u64(mut fixture) >> 11) / 9007199254740992.0 * 2.0 - 1.0
}

// build returns the n×n fixture in column-major order and row-major order.
fn build(n int) ([]f64, []f64) {
	mut fixture := Fixture{}
	mut rm := []f64{len: n * n}
	mut cm := []f64{len: n * n}
	for i in 0 .. n {
		for j in 0 .. n {
			v := next_uniform(mut fixture)
			rm[i * n + j] = v
			cm[i + j * n] = v
		}
	}
	return cm, rm
}

fn reps_for(n int) int {
	return match n {
		16 { 400 }
		32 { 100 }
		64 { 20 }
		128 { 5 }
		512 { 1 }
		else { 2 }
	}
}

fn main() {
	for n in sizes {
		a, a_rm := build(n)
		reps := reps_for(n)
		mut s := []f64{len: n}
		mut u := []f64{len: n * n}
		mut vt := []f64{len: n * n}
		// verification: reconstruction error
		mut w := a.clone()
		info := lapack64.dgesvd(.svd_all, .svd_all, n, n, mut w, n, s, mut u, n, mut vt,
			n, []f64{})
		if info != 0 {
			eprintln('dgesvd failed: ${info}')
			exit(1)
		}
		mut err := 0.0
		for i in 0 .. n {
			for j in 0 .. n {
				mut acc := 0.0
				for l in 0 .. n {
					acc += u[i + l * n] * s[l] * vt[l + j * n]
				}
				err = math.max(err, math.abs(acc - a[i + j * n]))
			}
		}
		if err > 1e-12 {
			eprintln('verification failed: err=${err}')
			exit(1)
		}
		// warmup
		w = a.clone()
		lapack64.dgesvd(.svd_all, .svd_all, n, n, mut w, n, s, mut u, n, mut vt, n, []f64{})
		mut t0 := time.sys_mono_now()
		for _ in 0 .. reps {
			w = a.clone()
			lapack64.dgesvd(.svd_all, .svd_all, n, n, mut w, n, s, mut u, n, mut vt, n,
				[]f64{})
		}
		all_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			w = a.clone()
			lapack64.dgesvd(.svd_none, .svd_none, n, n, mut w, n, s, mut u, 1, mut vt, 1,
				[]f64{})
		}
		val_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		// Jacobi reference path (computes singular values and vectors).
		mat := la.Matrix.raw(n, n, a_rm)
		la.rank(mat, 1e-10)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			la.rank(mat, 1e-10)
		}
		jac_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		// Divide and conquer driver.
		mut w2 := a.clone()
		mut s2 := []f64{len: n}
		mut u2 := []f64{len: n * n}
		mut vt2 := []f64{len: n * n}
		info2 := lapack64.dgesdd(.svd_all, n, n, mut w2, n, s2, mut u2, n, mut vt2, n)
		if info2 != 0 {
			eprintln('dgesdd failed: ${info2}')
			exit(1)
		}
		mut err2 := 0.0
		for i in 0 .. n {
			for j in 0 .. n {
				mut acc := 0.0
				for l in 0 .. n {
					acc += u2[i + l * n] * s2[l] * vt2[l + j * n]
				}
				err2 = math.max(err2, math.abs(acc - a[i + j * n]))
			}
		}
		if err2 > 1e-12 {
			eprintln('dgesdd verification failed: err=${err2}')
			exit(1)
		}
		w2 = a.clone()
		lapack64.dgesdd(.svd_all, n, n, mut w2, n, s2, mut u2, n, mut vt2, n)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			w2 = a.clone()
			lapack64.dgesdd(.svd_all, n, n, mut w2, n, s2, mut u2, n, mut vt2, n)
		}
		dd_all_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			w2 = a.clone()
			lapack64.dgesdd(.svd_none, n, n, mut w2, n, s2, mut u2, 1, mut vt2, 1)
		}
		dd_val_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		println('n=${n} reps=${reps} dgesvd_all_ms=${all_ms:.4} dgesvd_values_ms=${val_ms:.4} dgesdd_all_ms=${dd_all_ms:.4} dgesdd_values_ms=${dd_val_ms:.4} jacobi_rank_ms=${jac_ms:.4} recon_err=${err:.2e} dgesdd_recon_err=${err2:.2e}')
	}
}
