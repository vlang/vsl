module main

import os
import time
import vsl.blas
import vsl.float.float64
import vsl.la
import vsl.lapack
import vsl.ode

fn now_ms() f64 {
	return f64(time.sys_mono_now()) / 1_000_000.0
}

fn median_ms(samples []f64) f64 {
	mut s := samples.clone()
	s.sort()
	return s[s.len / 2]
}

fn emit_json(suite string, name string, size int, med_ms f64, extra string) {
	println('{"impl":"vsl","suite":"${suite}","case":"${name}","n":${size},"median_ms":${med_ms:.6f}${extra}}')
}

fn bench_dgemm() {
	for n in [256, 512, 1024] {
		mut a := []f64{len: n * n}
		mut b := []f64{len: n * n}
		mut c := []f64{len: n * n}
		for i in 0 .. n {
			for j in 0 .. n {
				a[i * n + j] = f64((i + j) % 7) * 0.01
				b[i * n + j] = f64((i * j) % 5) * 0.02
			}
		}
		warmups := 2
		reps := if n >= 1024 { 5 } else { 7 }
		for _ in 0 .. warmups {
			blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a, n, b, n, 0.0, mut c, n)
		}
		mut samples := []f64{cap: reps}
		for _ in 0 .. reps {
			t0 := now_ms()
			blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a, n, b, n, 0.0, mut c, n)
			samples << now_ms() - t0
		}
		med := median_ms(samples)
		gflops := (2.0 * f64(n) * f64(n) * f64(n)) / (med * 1_000_000.0)
		mut checksum := 0.0
		for i in 0 .. n {
			checksum += c[i * n + i]
		}
		emit_json('dgemm', 'dgemm_${n}', n, med, ',"gflops":${gflops:.3f},"checksum":${checksum:.6f},"backend":"${blas.dgemm_backend()}"')
	}
}

fn bench_dgesv() {
	for n in [128, 256, 512] {
		mut a0 := []f64{len: n * n}
		mut b0 := []f64{len: n}
		for i in 0 .. n {
			for j in 0 .. n {
				a0[i * n + j] = if i == j { f64(n) + 1.0 } else { f64((i + j) % 7) * 0.01 }
			}
			b0[i] = f64((i % 13) + 1) * 0.25
		}
		mut a := []f64{len: n * n}
		mut b := []f64{len: n}
		mut ipiv := []int{len: n}
		warmups := 2
		reps := if n >= 512 { 5 } else { 9 }
		for _ in 0 .. warmups {
			a = a0.clone()
			b = b0.clone()
			info := lapack.dgesv(n, 1, mut a, n, mut ipiv, mut b, 1)
			if info != 0 {
				panic('dgesv failed with info=${info}')
			}
		}
		mut samples := []f64{cap: reps}
		for _ in 0 .. reps {
			a = a0.clone()
			b = b0.clone()
			t0 := now_ms()
			info := lapack.dgesv(n, 1, mut a, n, mut ipiv, mut b, 1)
			samples << now_ms() - t0
			if info != 0 {
				panic('dgesv failed with info=${info}')
			}
		}
		med := median_ms(samples)
		mut checksum := 0.0
		for v in b {
			checksum += v
		}
		emit_json('dgesv', 'dgesv_${n}', n, med, ',"checksum":${checksum:.6f}')
	}
}

fn build_laplacian_2d(rows int, cols int) &la.CSRMatrix[f64] {
	n := rows * cols
	mut entries := la.Triplet.new[f64](n, n, 5 * n)
	for r in 0 .. rows {
		for c in 0 .. cols {
			idx := r * cols + c
			if r > 0 {
				entries.put(idx, idx - cols, -1.0) or { panic(err) }
			}
			if c > 0 {
				entries.put(idx, idx - 1, -1.0) or { panic(err) }
			}
			entries.put(idx, idx, 4.0) or { panic(err) }
			if c + 1 < cols {
				entries.put(idx, idx + 1, -1.0) or { panic(err) }
			}
			if r + 1 < rows {
				entries.put(idx, idx + cols, -1.0) or { panic(err) }
			}
		}
	}
	return entries.to_csr() or { panic(err) }
}

fn bench_sparse() {
	grids := [[100, 100], [200, 500]]
	for grid in grids {
		rows := grid[0]
		cols := grid[1]
		n := rows * cols
		mat := build_laplacian_2d(rows, cols)
		mut x := []f64{len: n}
		mut b := []f64{len: n}
		for i in 0 .. n {
			x[i] = f64((i % 17) + 1) * 0.05
			b[i] = 1.0
		}
		mut y := []f64{len: n}

		// SpMV via matvec_into
		spmv_inner := if n <= 10000 { 100 } else { 20 }
		spmv_reps := 9
		for _ in 0 .. 3 {
			mat.matvec_into(x, mut y) or { panic(err) }
		}
		mut spmv_samples := []f64{cap: spmv_reps}
		for _ in 0 .. spmv_reps {
			t0 := now_ms()
			for _ in 0 .. spmv_inner {
				mat.matvec_into(x, mut y) or { panic(err) }
			}
			spmv_samples << (now_ms() - t0) / f64(spmv_inner)
		}
		spmv_med := median_ms(spmv_samples)
		mut spmv_sum := 0.0
		for v in y {
			spmv_sum += v
		}
		emit_json('sparse_spmv', 'spmv_${n}', n, spmv_med, ',"nnz":${mat.nnz()},"checksum":${spmv_sum:.6f}')

		// CG
		cg_reps := if n <= 10000 { 7 } else { 5 }
		mut cg_res := mat.conjugate_gradient(b, 1e-8, 2000) or { panic(err) }
		if !cg_res.converged {
			panic('CG did not converge at n=${n}')
		}
		mut cg_samples := []f64{cap: cg_reps}
		for _ in 0 .. cg_reps {
			t0 := now_ms()
			cg_res = mat.conjugate_gradient(b, 1e-8, 2000) or { panic(err) }
			cg_samples << now_ms() - t0
		}
		cg_med := median_ms(cg_samples)
		mut cg_sum := 0.0
		for v in cg_res.x {
			cg_sum += v
		}
		emit_json('sparse_cg', 'cg_${n}', n, cg_med, ',"iterations":${cg_res.iterations},"residual_norm":${cg_res.residual_norm:.6e},"checksum":${cg_sum:.6f}')
	}
}

fn lotka_volterra(_ f64, y []f64, _ []f64) []f64 {
	return [1.5 * y[0] - y[0] * y[1], y[0] * y[1] - 3.0 * y[1]]
}

fn bench_ode() {
	reps := 100
	warmups := 5

	for _ in 0 .. warmups {
		_ = ode.solve_rk45(lotka_volterra, ode.RK45Params{
			t_start:       0.0
			t_end:         10.0
			initial_state: [10.0, 5.0]
			abs_tol:       1e-10
			rel_tol:       1e-8
		}) or { panic(err) }
	}
	mut samples45 := []f64{cap: reps}
	mut res45 := ode.RK45Result{}
	for _ in 0 .. reps {
		t0 := now_ms()
		res45 = ode.solve_rk45(lotka_volterra, ode.RK45Params{
			t_start:       0.0
			t_end:         10.0
			initial_state: [10.0, 5.0]
			abs_tol:       1e-10
			rel_tol:       1e-8
		}) or { panic(err) }
		samples45 << now_ms() - t0
	}
	emit_json('ode', 'lotka_rk45', 2, median_ms(samples45), ',"n_calls":${res45.n_calls},"n_accepted":${res45.n_accepted},"n_rejected":${res45.n_rejected},"y0":${res45.state[0]:.9f},"y1":${res45.state[1]:.9f}')

	for _ in 0 .. warmups {
		_ = ode.solve_rk23(lotka_volterra, ode.RK23Params{
			t_start:       0.0
			t_end:         10.0
			initial_state: [10.0, 5.0]
			abs_tol:       1e-10
			rel_tol:       1e-8
		}) or { panic(err) }
	}
	mut samples23 := []f64{cap: reps}
	mut res23 := ode.RK23Result{}
	for _ in 0 .. reps {
		t0 := now_ms()
		res23 = ode.solve_rk23(lotka_volterra, ode.RK23Params{
			t_start:       0.0
			t_end:         10.0
			initial_state: [10.0, 5.0]
			abs_tol:       1e-10
			rel_tol:       1e-8
		}) or { panic(err) }
		samples23 << now_ms() - t0
	}
	emit_json('ode', 'lotka_rk23', 2, median_ms(samples23), ',"n_calls":${res23.n_calls},"n_accepted":${res23.n_accepted},"n_rejected":${res23.n_rejected},"y0":${res23.state[0]:.9f},"y1":${res23.state[1]:.9f}')
}

fn bench_vmath() {
	n := 1_048_576
	mut xs := []f64{len: n}
	mut pos := []f64{len: n}
	mut dst := []f64{len: n}
	for i in 0 .. n {
		t := f64(i) / f64(n)
		xs[i] = -8.0 + 16.0 * t
		pos[i] = 0.001 + 1000.0 * t
	}
	reps := 21
	for _ in 0 .. 3 {
		float64.exp_unitary_to(mut dst, xs)
		float64.log_unitary_to(mut dst, pos)
	}
	mut exp_samples := []f64{cap: reps}
	for _ in 0 .. reps {
		t0 := now_ms()
		float64.exp_unitary_to(mut dst, xs)
		exp_samples << now_ms() - t0
	}
	exp_med := median_ms(exp_samples)
	mut exp_sum := 0.0
	for v in dst {
		exp_sum += v
	}
	emit_json('vmath', 'exp_f64_1m', n, exp_med, ',"ns_per_elem":${(exp_med * 1e6) / f64(n):.3f},"vectorized":${float64.vmath_vectorized()},"checksum":${exp_sum:.6f}')

	mut log_samples := []f64{cap: reps}
	for _ in 0 .. reps {
		t0 := now_ms()
		float64.log_unitary_to(mut dst, pos)
		log_samples << now_ms() - t0
	}
	log_med := median_ms(log_samples)
	mut log_sum := 0.0
	for v in dst {
		log_sum += v
	}
	emit_json('vmath', 'log_f64_1m', n, log_med, ',"ns_per_elem":${(log_med * 1e6) / f64(n):.3f},"vectorized":${float64.vmath_vectorized()},"checksum":${log_sum:.6f}')
}

fn main() {
	which := if os.args.len > 1 { os.args[1] } else { 'all' }
	if which in ['all', 'dgemm'] {
		bench_dgemm()
	}
	if which in ['all', 'dgesv'] {
		bench_dgesv()
	}
	if which in ['all', 'sparse'] {
		bench_sparse()
	}
	if which in ['all', 'ode'] {
		bench_ode()
	}
	if which in ['all', 'vmath'] {
		bench_vmath()
	}
}
