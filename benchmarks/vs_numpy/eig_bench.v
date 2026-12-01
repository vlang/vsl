module main

import math
import time
import vsl.lapack.lapack64

// Matched non-symmetric eigenproblem benchmark: pure-V lapack64.dgeev vs
// numpy.linalg.eig / eigvals on the same deterministic square fixtures (see
// eig_baseline.py).

const fixture_seed = u64(20261130)
const sizes = [16, 32, 64, 128, 256]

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

// build returns the n×n fixture in column-major order.
fn build(n int) []f64 {
	mut fixture := Fixture{}
	mut cm := []f64{len: n * n}
	for i in 0 .. n {
		for j in 0 .. n {
			cm[i + j * n] = next_uniform(mut fixture)
		}
	}
	return cm
}

fn reps_for(n int) int {
	return match n {
		16 { 400 }
		32 { 100 }
		64 { 30 }
		128 { 6 }
		else { 3 }
	}
}

// residual returns max |A v - v Λ| using the LAPACK real-pair convention.
fn residual(n int, a []f64, wr []f64, wi []f64, vr []f64) f64 {
	mut worst := 0.0
	mut j := 0
	for j < n {
		if wi[j] == 0 {
			for i in 0 .. n {
				mut acc := 0.0
				for l in 0 .. n {
					acc += a[i + l * n] * vr[l + j * n]
				}
				worst = math.max(worst, math.abs(acc - wr[j] * vr[i + j * n]))
			}
			j++
		} else {
			for i in 0 .. n {
				mut re := 0.0
				mut im := 0.0
				for l in 0 .. n {
					re += a[i + l * n] * vr[l + j * n]
					im += a[i + l * n] * vr[l + (j + 1) * n]
				}
				xr := re - (wr[j] * vr[i + j * n] - wi[j] * vr[i + (j + 1) * n])
				xi := im - (wr[j] * vr[i + (j + 1) * n] + wi[j] * vr[i + j * n])
				worst = math.max(worst, math.max(math.abs(xr), math.abs(xi)))
			}
			j += 2
		}
	}
	return worst
}

fn main() {
	for n in sizes {
		a := build(n)
		reps := reps_for(n)
		mut wr := []f64{len: n}
		mut wi := []f64{len: n}
		mut vr := []f64{len: n * n}
		mut vl := []f64{len: n * n}
		mut dv := []f64{len: 1}
		mut w := a.clone()
		info := lapack64.dgeev(.left_ev_none, .right_ev_compute, n, mut w, n, mut wr, mut wi, mut
			dv, 1, mut vr, n)
		if info != 0 {
			eprintln('dgeev failed: ${info}')
			exit(1)
		}
		err := residual(n, a, wr, wi, vr)
		if err > 1e-11 {
			eprintln('verification failed: err=${err}')
			exit(1)
		}
		mut t0 := time.sys_mono_now()
		for _ in 0 .. reps {
			w = a.clone()
			lapack64.dgeev(.left_ev_none, .right_ev_compute, n, mut w, n, mut wr, mut wi, mut
				dv, 1, mut vr, n)
		}
		vec_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			w = a.clone()
			lapack64.dgeev(.left_ev_none, .right_ev_none, n, mut w, n, mut wr, mut wi, mut
				dv, 1, mut dv, 1)
		}
		val_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		t0 = time.sys_mono_now()
		for _ in 0 .. reps {
			w = a.clone()
			lapack64.dgeev(.left_ev_compute, .right_ev_compute, n, mut w, n, mut wr, mut wi, mut
				vl, n, mut vr, n)
		}
		both_ms := f64(time.sys_mono_now() - t0) / 1e6 / f64(reps)
		// Phase breakdown for the right-vector run.
		println('n=${n} reps=${reps} dgeev_right_ms=${vec_ms:.4f} dgeev_values_ms=${val_ms:.4f} dgeev_both_ms=${both_ms:.4f} resid=${err:.2e}')
	}
}
