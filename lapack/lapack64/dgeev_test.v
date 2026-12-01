module lapack64

import math

// ---- helpers (column-major) ----

// mat_mul returns the m×n product of the m×k matrix a and the k×n matrix b.
fn mat_mul(m int, n int, k int, a []f64, b []f64) []f64 {
	mut c := []f64{len: m * n}
	for j in 0 .. n {
		for l in 0 .. k {
			blj := b[l + j * k]
			for i in 0 .. m {
				c[i + j * m] += a[i + l * m] * blj
			}
		}
	}
	return c
}

fn transpose_cm(m int, n int, a []f64) []f64 {
	mut t := []f64{len: m * n}
	for i in 0 .. m {
		for j in 0 .. n {
			t[j + i * n] = a[i + j * m]
		}
	}
	return t
}

fn identity_dist(n int, q []f64) f64 {
	// ‖QᵀQ − I‖_F
	g := mat_mul(n, n, n, transpose_cm(n, n, q), q)
	mut s := 0.0
	for i in 0 .. n {
		for j in 0 .. n {
			d := g[i + j * n] - if i == j { 1.0 } else { 0.0 }
			s += d * d
		}
	}
	return math.sqrt(s)
}

fn is_hessenberg(n int, h []f64) bool {
	for j in 0 .. n {
		for i in j + 2 .. n {
			if h[i + j * n] != 0 {
				return false
			}
		}
	}
	return true
}

struct GLcg {
mut:
	state u64
}

fn (mut r GLcg) next() f64 {
	r.state = r.state * 6364136223846793005 + 1442695040888963407
	return f64((r.state >> 11) & 0x1fffffffffffff) / f64(u64(1) << 53) * 2.0 - 1.0
}

fn rand_nonsym(n int, seed u64) []f64 {
	mut r := GLcg{
		state: seed
	}
	mut a := []f64{len: n * n}
	for i in 0 .. n * n {
		a[i] = r.next()
	}
	return a
}

fn fro(a []f64) f64 {
	mut s := 0.0
	for v in a {
		s += v * v
	}
	return math.sqrt(s)
}

// from_rows builds a column-major matrix from row-major literal data.
fn from_rows(m int, n int, rows []f64) []f64 {
	mut a := []f64{len: m * n}
	for i in 0 .. m {
		for j in 0 .. n {
			a[i + j * m] = rows[i * n + j]
		}
	}
	return a
}

// eps_n is the tolerance scale used for backward-error checks.
fn eps_n(n int) f64 {
	return 60.0 * f64(math.max(n, 1)) * 2.220446049250313e-16
}

// ---- dgehrd / dorghr ----

fn hess_check(n int, ilo int, ihi int, a0 []f64, label string) {
	mut a := a0.clone()
	mut tau := []f64{len: math.max(1, n - 1)}
	info := dgehrd(n, ilo, ihi, mut a, n, mut tau)
	assert info == 0, '${label}: dgehrd info=${info}'
	mut h := a.clone()
	for j in 0 .. n {
		for i in j + 2 .. n {
			h[i + j * n] = 0
		}
	}
	mut q := a.clone()
	dorghr(n, ilo, ihi, mut q, n, tau)
	assert identity_dist(n, q) < eps_n(n), '${label}: Q not orthogonal ${identity_dist(n, q)}'
	// A = Q H Qᵀ
	qh := mat_mul(n, n, n, q, h)
	rec := mat_mul(n, n, n, qh, transpose_cm(n, n, q))
	mut d := 0.0
	for i in 0 .. n * n {
		d += (rec[i] - a0[i]) * (rec[i] - a0[i])
	}
	nrm := math.max(fro(a0), 1e-300)
	assert math.sqrt(d) / nrm < eps_n(n), '${label}: ‖A − QHQᵀ‖/‖A‖ = ${math.sqrt(d) / nrm}'
	assert is_hessenberg(n, h)
}

fn test_dgehrd_dorghr_reconstruction() {
	for n in [1, 2, 3, 4, 5, 8, 17, 40, 65] {
		hess_check(n, 1, n, rand_nonsym(n, u64(n) * 17 + 3), 'n=${n}')
	}
}

fn test_dgehrd_dorghr_partial_range() {
	// A matrix that is block upper triangular outside ilo:ihi.
	n := 9
	ilo := 3
	ihi := 7
	mut a := rand_nonsym(n, 99)
	for j in 0 .. n {
		for i in 0 .. n {
			if (j < ilo - 1 && i > j) || (i > ihi - 1 && i > j) {
				a[i + j * n] = 0
			}
		}
	}
	hess_check(n, ilo, ihi, a, 'partial')
}

fn test_dgehrd_argument_errors() {
	mut a := []f64{len: 9}
	mut tau := []f64{len: 2}
	assert dgehrd(-1, 1, 1, mut a, 3, mut tau) == -1
	assert dgehrd(3, 0, 3, mut a, 3, mut tau) == -2
	assert dgehrd(3, 1, 4, mut a, 3, mut tau) == -3
	assert dgehrd(3, 1, 3, mut a, 2, mut tau) == -5
	assert dgehrd(0, 1, 0, mut a, 1, mut tau) == 0
	// A single active row is already in Hessenberg form.
	assert dgehrd(3, 2, 2, mut a, 3, mut tau) == 0
}

// ---- dlanv2 ----

fn test_dlanv2_standardization() {
	mut r := GLcg{
		state: 12345
	}
	for _ in 0 .. 500 {
		a0 := r.next() * 3
		b0 := r.next() * 3
		c0 := r.next() * 3
		d0 := r.next() * 3
		a, b, c, d, rt1r, rt1i, rt2r, rt2i, cs, sn := dlanv2(a0, b0, c0, d0)
		assert math.abs(cs * cs + sn * sn - 1) < 1e-14
		// [a0 b0; c0 d0] = [cs -sn; sn cs] [a b; c d] [cs sn; -sn cs]
		rot := [cs, sn, -sn, cs] // column-major [cs -sn; sn cs]
		t := [a, c, b, d]
		m := mat_mul(2, 2, 2, mat_mul(2, 2, 2, rot, t), transpose_cm(2, 2, rot))
		orig := [a0, c0, b0, d0]
		for i in 0 .. 4 {
			assert math.abs(m[i] - orig[i]) < 1e-13, 'dlanv2 reconstruction'
		}
		if c == 0 {
			assert rt1i == 0 && rt2i == 0
			assert rt1r == a && rt2r == d
		} else {
			assert a == d
			assert b * c < 0
			assert rt1i > 0 && rt2i == -rt1i
		}
	}
}

// ---- dhseqr ----

fn schur_check(n int, h0 []f64, compz SchurComp, label string) {
	mut t := h0.clone()
	mut z := rand_nonsym(n, 5) // overwritten by schur_hess
	if compz == .schur_orig {
		for i in 0 .. n * n {
			z[i] = if i % (n + 1) == 0 { 1.0 } else { 0.0 }
		}
	}
	mut wr := []f64{len: n}
	mut wi := []f64{len: n}
	info := dhseqr(.eigenvalues_and_schur, compz, n, 1, n, mut t, n, mut wr, mut wi, mut z,
		n)
	assert info == 0, '${label}: dhseqr info=${info}'
	assert identity_dist(n, z) < eps_n(n), '${label}: Z not orthogonal'
	// H = Z T Zᵀ
	rec := mat_mul(n, n, n, mat_mul(n, n, n, z, t), transpose_cm(n, n, z))
	mut d := 0.0
	for i in 0 .. n * n {
		d += (rec[i] - h0[i]) * (rec[i] - h0[i])
	}
	assert math.sqrt(d) / math.max(fro(h0), 1e-300) < eps_n(n), '${label}: ‖H − ZTZᵀ‖ too large'
	// T is quasi-upper-triangular and eigenvalues match its diagonal blocks.
	mut i := 0
	for i < n {
		for r in i + 2 .. n {
			for c in 0 .. i {
				_ = c
				assert t[r + i * n] == 0
			}
		}
		if i < n - 1 && t[i + 1 + i * n] != 0 {
			assert t[i + i * n] == t[i + 1 + (i + 1) * n]
			assert t[i + (i + 1) * n] * t[i + 1 + i * n] < 0
			assert wi[i] > 0 && wi[i + 1] == -wi[i] && wr[i] == t[i + i * n]
			i += 2
		} else {
			assert wi[i] == 0 && wr[i] == t[i + i * n]
			i++
		}
	}
	for c in 0 .. n {
		for r in c + 2 .. n {
			assert t[r + c * n] == 0
		}
	}
	// No two consecutive subdiagonal entries are both nonzero.
	for k in 0 .. n - 2 {
		assert !(t[k + 1 + k * n] != 0 && t[k + 2 + (k + 1) * n] != 0)
	}
	// Eigenvalues-only agrees.
	mut t2 := h0.clone()
	mut wr2 := []f64{len: n}
	mut wi2 := []f64{len: n}
	mut zz := []f64{len: 1}
	info2 := dhseqr(.eigenvalues_only, .schur_none, n, 1, n, mut t2, n, mut wr2, mut wi2,
		mut zz, 1)
	assert info2 == 0
	mut e1 := []f64{}
	mut e2 := []f64{}
	for k in 0 .. n {
		e1 << wr[k] * 1000.0 + wi[k]
		e2 << wr2[k] * 1000.0 + wi2[k]
	}
	e1.sort()
	e2.sort()
	for k in 0 .. n {
		assert math.abs(e1[k] - e2[k]) < 1e-9 * (1 + math.abs(e1[k])), '${label}: values-only eigenvalue mismatch'
	}
}

fn hessenberg_of(n int, a0 []f64) ([]f64, []f64) {
	mut a := a0.clone()
	mut tau := []f64{len: math.max(1, n - 1)}
	dgehrd(n, 1, n, mut a, n, mut tau)
	mut q := a.clone()
	dorghr(n, 1, n, mut q, n, tau)
	for j in 0 .. n {
		for i in j + 2 .. n {
			a[i + j * n] = 0
		}
	}
	return a, q
}

fn test_dhseqr_schur_of_hessenberg() {
	for n in [1, 2, 3, 4, 5, 6, 9, 16, 33, 64] {
		h, _ := hessenberg_of(n, rand_nonsym(n, u64(n) * 31 + 1))
		schur_check(n, h, .schur_hess, 'I n=${n}')
		schur_check(n, h, .schur_orig, 'V n=${n}')
	}
}

fn test_dhseqr_argument_errors() {
	mut h := []f64{len: 9}
	mut wr := []f64{len: 3}
	mut wi := []f64{len: 3}
	mut z := []f64{len: 9}
	assert dhseqr(.eigenvalues_only, .schur_none, -1, 1, 1, mut h, 3, mut wr, mut wi, mut
		z, 3) == -3
	assert dhseqr(.eigenvalues_only, .schur_none, 3, 0, 3, mut h, 3, mut wr, mut wi, mut
		z, 3) == -4
	assert dhseqr(.eigenvalues_only, .schur_none, 3, 1, 4, mut h, 3, mut wr, mut wi, mut
		z, 3) == -5
	assert dhseqr(.eigenvalues_only, .schur_none, 3, 1, 3, mut h, 2, mut wr, mut wi, mut
		z, 3) == -7
}

// ---- dgeev ----

// geev_check computes the full eigendecomposition and verifies the residuals
// of right and left eigenvectors, the normalization, and returns (wr, wi).
fn geev_check(n int, a0 []f64, label string) ([]f64, []f64) {
	mut a := a0.clone()
	mut wr := []f64{len: n}
	mut wi := []f64{len: n}
	mut vl := []f64{len: n * n}
	mut vr := []f64{len: n * n}
	info := dgeev(.left_ev_compute, .right_ev_compute, n, mut a, n, mut wr, mut wi, mut
		vl, n, mut vr, n)
	assert info == 0, '${label}: dgeev info=${info}'
	anrm := math.max(fro(a0), 1e-300)
	at := transpose_cm(n, n, a0)
	tol := eps_n(n) * 4
	for j in 0 .. n {
		// Build the complex eigenvector (re, im) for eigenvalue j.
		mut re := []f64{len: n}
		mut im := []f64{len: n}
		mut lre := []f64{len: n}
		mut lim := []f64{len: n}
		if wi[j] == 0 {
			for k in 0 .. n {
				re[k] = vr[k + j * n]
				lre[k] = vl[k + j * n]
			}
		} else if wi[j] > 0 {
			assert j + 1 < n && wi[j + 1] == -wi[j] && wr[j + 1] == wr[j], '${label}: pair layout'
			for k in 0 .. n {
				re[k] = vr[k + j * n]
				im[k] = vr[k + (j + 1) * n]
				lre[k] = vl[k + j * n]
				lim[k] = vl[k + (j + 1) * n]
			}
		} else {
			assert j > 0 && wi[j - 1] == -wi[j], '${label}: pair layout (second)'
			for k in 0 .. n {
				re[k] = vr[k + (j - 1) * n]
				im[k] = -vr[k + j * n]
				lre[k] = vl[k + (j - 1) * n]
				lim[k] = -vl[k + j * n]
			}
		}
		// Unit norm.
		mut nv := 0.0
		mut nu := 0.0
		for k in 0 .. n {
			nv += re[k] * re[k] + im[k] * im[k]
			nu += lre[k] * lre[k] + lim[k] * lim[k]
		}
		assert math.abs(math.sqrt(nv) - 1) < 1e-13, '${label}: right vector ${j} not unit'
		assert math.abs(math.sqrt(nu) - 1) < 1e-13, '${label}: left vector ${j} not unit'
		// Right residual: A v − λ v.
		are := mat_mul(n, 1, n, a0, re)
		aim := mat_mul(n, 1, n, a0, im)
		mut rr := 0.0
		for k in 0 .. n {
			xr := are[k] - (wr[j] * re[k] - wi[j] * im[k])
			xi := aim[k] - (wr[j] * im[k] + wi[j] * re[k])
			rr += xr * xr + xi * xi
		}
		assert math.sqrt(rr) / anrm < tol, '${label}: right residual ${math.sqrt(rr) / anrm} for λ${j}'
		// Left residual: Aᵀ u − conj(λ) u.
		are2 := mat_mul(n, 1, n, at, lre)
		aim2 := mat_mul(n, 1, n, at, lim)
		mut lr := 0.0
		for k in 0 .. n {
			xr := are2[k] - (wr[j] * lre[k] + wi[j] * lim[k])
			xi := aim2[k] - (wr[j] * lim[k] - wi[j] * lre[k])
			lr += xr * xr + xi * xi
		}
		assert math.sqrt(lr) / anrm < tol, '${label}: left residual ${math.sqrt(lr) / anrm} for λ${j}'
		// Largest component of a complex vector is real.
		if wi[j] > 0 {
			mut kmax := 0
			for k in 1 .. n {
				if re[k] * re[k] + im[k] * im[k] > re[kmax] * re[kmax] + im[kmax] * im[kmax] {
					kmax = k
				}
			}
			mx2 := re[kmax] * re[kmax] + im[kmax] * im[kmax]
			mut second := 0.0
			for k in 0 .. n {
				if k != kmax {
					second = math.max(second, re[k] * re[k] + im[k] * im[k])
				}
			}
			// With ties (e.g. roots of unity) the choice of component is arbitrary.
			if second < mx2 * (1 - 1e-8) {
				assert math.abs(im[kmax]) < 1e-12, '${label}: largest component not real'
			}
		}
	}
	// Eigenvalues-only run produces the same spectrum.
	mut a2 := a0.clone()
	mut wr2 := []f64{len: n}
	mut wi2 := []f64{len: n}
	mut dv := []f64{len: 1}
	info2 := dgeev(.left_ev_none, .right_ev_none, n, mut a2, n, mut wr2, mut wi2, mut dv,
		1, mut dv, 1)
	assert info2 == 0
	assert spectrum_dist(n, wr, wi, wr2, wi2) < 1e-9 * (1 + anrm), '${label}: spectrum differs between job variants'
	return wr, wi
}

// spectrum_dist returns the maximum matching distance between two spectra
// (greedy matching; adequate for well-separated test spectra).
fn spectrum_dist(n int, wr1 []f64, wi1 []f64, wr2 []f64, wi2 []f64) f64 {
	mut used := []bool{len: n}
	mut worst := 0.0
	for i in 0 .. n {
		mut best := math.inf(1)
		mut bj := -1
		for j in 0 .. n {
			if used[j] {
				continue
			}
			d := math.hypot(wr1[i] - wr2[j], wi1[i] - wi2[j])
			if d < best {
				best = d
				bj = j
			}
		}
		used[bj] = true
		worst = math.max(worst, best)
	}
	return worst
}

fn test_dgeev_random_residuals() {
	for n in [1, 2, 3, 4, 5, 7, 10, 16, 33, 64, 100] {
		geev_check(n, rand_nonsym(n, u64(n) * 1009 + 7), 'random n=${n}')
	}
}

fn test_dgeev_one_by_one_and_two_by_two() {
	wr, wi := geev_check(1, [3.5], '1x1')
	assert wr[0] == 3.5 && wi[0] == 0
	// Rotation: eigenvalues ±i.
	wr2, wi2 := geev_check(2, from_rows(2, 2, [0.0, -1.0, 1.0, 0.0]), 'rotation')
	assert math.abs(wr2[0]) < 1e-15 && math.abs(wr2[1]) < 1e-15
	assert math.abs(wi2[0] - 1) < 1e-15 && math.abs(wi2[1] + 1) < 1e-15
	// Real 2x2.
	wr3, _ := geev_check(2, from_rows(2, 2, [2.0, 1.0, 1.0, 2.0]), 'sym2')
	mut e := [wr3[0], wr3[1]]
	e.sort()
	assert math.abs(e[0] - 1) < 1e-14 && math.abs(e[1] - 3) < 1e-14
	geev_check(2, from_rows(2, 2, [1.0, 1e6, 0.0, 2.0]), 'triangular2')
}

fn test_dgeev_zero_and_identity() {
	for n in [1, 3, 8] {
		wr, wi := geev_check(n, []f64{len: n * n}, 'zero n=${n}')
		for k in 0 .. n {
			assert wr[k] == 0 && wi[k] == 0
		}
		mut id := []f64{len: n * n}
		for k in 0 .. n {
			id[k + k * n] = 1
		}
		wr2, wi2 := geev_check(n, id, 'identity n=${n}')
		for k in 0 .. n {
			assert wr2[k] == 1 && wi2[k] == 0
		}
	}
}

fn test_dgeev_symmetric_matches_dsyev() {
	for n in [3, 6, 11, 30, 60] {
		g := rand_nonsym(n, u64(n) + 400)
		mut s := []f64{len: n * n}
		for i in 0 .. n {
			for j in 0 .. n {
				s[i + j * n] = 0.5 * (g[i + j * n] + g[j + i * n])
			}
		}
		wr, wi := geev_check(n, s, 'symmetric n=${n}')
		for k in 0 .. n {
			assert wi[k] == 0, 'symmetric matrix must have real eigenvalues'
		}
		mut sym := s.clone()
		mut w := []f64{len: n}
		mut work := []f64{len: math.max(1, 3 * n - 1)}
		dsyev(.ev_none, .upper, n, mut sym, n, mut w, mut work, work.len)
		mut got := wr.clone()
		got.sort()
		for k in 0 .. n {
			assert math.abs(got[k] - w[k]) < 1e-12 * (1 + math.abs(w[k])) * f64(n), 'n=${n}: eigenvalue ${k}: ${got[k]} vs ${w[k]}'
		}
	}
}

// companion returns the companion matrix of the monic polynomial with the
// given coefficients c[0] + c[1]x + ... + c[n-1]x^(n-1) + x^n.
fn companion(c []f64) []f64 {
	n := c.len
	mut a := []f64{len: n * n}
	for i in 1 .. n {
		a[i + (i - 1) * n] = 1
	}
	for i in 0 .. n {
		a[i + (n - 1) * n] = -c[i]
	}
	return a
}

// poly_from_roots multiplies out (x - r) for real roots and (x² - 2a x + a²+b²)
// for complex pairs (a ± bi) given as (a, b) with b > 0; it returns the
// coefficients c[0..n-1] of the monic polynomial.
fn poly_from_roots(real_roots []f64, pairs [][]f64) []f64 {
	mut p := [1.0] // coefficients, low to high
	for r in real_roots {
		mut q := []f64{len: p.len + 1}
		for i in 0 .. p.len {
			q[i + 1] += p[i]
			q[i] -= r * p[i]
		}
		p = q.clone()
	}
	for pr in pairs {
		a := pr[0]
		b := pr[1]
		mut q := []f64{len: p.len + 2}
		for i in 0 .. p.len {
			q[i + 2] += p[i]
			q[i + 1] -= 2 * a * p[i]
			q[i] += (a * a + b * b) * p[i]
		}
		p = q.clone()
	}
	return p[..p.len - 1].clone()
}

fn test_dgeev_companion_known_roots() {
	real_roots := [1.0, 2.0, -3.0, 0.5, 4.0]
	pairs := [[1.0, 2.0], [-2.0, 0.5]]
	c := poly_from_roots(real_roots, pairs)
	n := c.len
	wr, wi := geev_check(n, companion(c), 'companion')
	mut er := real_roots.clone()
	mut ei := []f64{len: real_roots.len}
	for p in pairs {
		er << p[0]
		ei << p[1]
		er << p[0]
		ei << -p[1]
	}
	assert spectrum_dist(n, er, ei, wr, wi) < 1e-9
	// A larger companion: roots 1..10 (moderately ill-conditioned).
	mut rr := []f64{}
	for k in 1 .. 11 {
		rr << f64(k)
	}
	c2 := poly_from_roots(rr, [][]f64{})
	wr2, wi2 := geev_check(10, companion(c2), 'companion 1..10')
	assert spectrum_dist(10, rr, []f64{len: 10}, wr2, wi2) < 1e-5
}

fn test_dgeev_jordan_block_defective() {
	// A single 5×5 Jordan block: eigenvalue 2 with algebraic multiplicity 5.
	// Eigenvalues are perturbed at the eps^(1/5) level (~7e-4).
	n := 5
	mut a := []f64{len: n * n}
	for i in 0 .. n {
		a[i + i * n] = 2
		if i + 1 < n {
			a[i + (i + 1) * n] = 1
		}
	}
	wr, wi := geev_check(n, a, 'jordan')
	for k in 0 .. n {
		assert math.hypot(wr[k] - 2, wi[k]) < 5e-3, 'jordan eigenvalue ${k}: ${wr[k]} + ${wi[k]}i'
	}
}

fn test_dgeev_non_normal_triangular() {
	// Strongly non-normal upper triangular matrix: eigenvalues are the diagonal.
	n := 12
	mut a := []f64{len: n * n}
	for j in 0 .. n {
		for i in 0 .. j {
			a[i + j * n] = 50.0 * f64(1 + (i + 2 * j) % 5)
		}
		a[j + j * n] = f64(j + 1)
	}
	wr, wi := geev_check(n, a, 'non-normal triangular')
	mut want := []f64{}
	for j in 0 .. n {
		want << f64(j + 1)
	}
	assert spectrum_dist(n, want, []f64{len: n}, wr, wi) < 1e-9
}

fn test_dgeev_permutation_matrix_roots_of_unity() {
	n := 7
	mut a := []f64{len: n * n}
	for i in 0 .. n {
		a[(i + 1) % n + i * n] = 1
	}
	wr, wi := geev_check(n, a, 'cyclic permutation')
	mut er := []f64{}
	mut ei := []f64{}
	for k in 0 .. n {
		er << math.cos(2 * math.pi * f64(k) / f64(n))
		ei << math.sin(2 * math.pi * f64(k) / f64(n))
	}
	assert spectrum_dist(n, er, ei, wr, wi) < 1e-13
}

fn test_dgeev_balancing_isolates_eigenvalues() {
	// Block upper triangular after a permutation: dgebal isolates part of the
	// spectrum, including rows/columns with a single nonzero.
	n := 8
	mut a := rand_nonsym(n, 321)
	// Make rows 3 and 5 and column 6 almost empty to trigger permutations.
	for j in 0 .. n {
		if j != 3 {
			a[3 + j * n] = 0
		}
		if j != 5 {
			a[5 + j * n] = 0
		}
	}
	for i in 0 .. n {
		if i != 6 {
			a[i + 6 * n] = 0
		}
	}
	geev_check(n, a, 'permuted blocks')
}

fn test_dgeev_badly_scaled_rows_and_columns() {
	// D*A*D^-1 with a wide dynamic range: balancing must keep accuracy.
	n := 9
	base := rand_nonsym(n, 777)
	mut a := base.clone()
	mut dd := []f64{len: n}
	for i in 0 .. n {
		dd[i] = math.pow(10.0, f64(i) - 4.0)
	}
	for i in 0 .. n {
		for j in 0 .. n {
			a[i + j * n] = dd[i] * base[i + j * n] / dd[j]
		}
	}
	wr0, wi0 := geev_check(n, base, 'base')
	wr1, wi1 := geev_check(n, a, 'scaled similarity')
	assert spectrum_dist(n, wr0, wi0, wr1, wi1) < 1e-8
}

fn test_dgeev_tiny_and_huge_entries() {
	n := 6
	base := rand_nonsym(n, 4242)
	wr0, wi0 := geev_check(n, base, 'unit scale')
	for scale in [1e-250, 1e-150, 1e150, 1e250] {
		mut a := base.clone()
		for i in 0 .. n * n {
			a[i] *= scale
		}
		mut wr := []f64{len: n}
		mut wi := []f64{len: n}
		mut vr := []f64{len: n * n}
		mut vl := []f64{len: 1}
		info := dgeev(.left_ev_none, .right_ev_compute, n, mut a, n, mut wr, mut wi, mut
			vl, 1, mut vr, n)
		assert info == 0, 'scale ${scale}: info=${info}'
		for k in 0 .. n {
			wr[k] /= scale
			wi[k] /= scale
		}
		assert spectrum_dist(n, wr0, wi0, wr, wi) < 1e-9, 'scale ${scale}: spectrum'
		// Right residual (in units of the unscaled matrix).
		for j in 0 .. n {
			if wi[j] != 0 {
				continue
			}
			col := vr[j * n..(j + 1) * n].clone()
			av := mat_mul(n, 1, n, base, col)
			mut rr := 0.0
			for k in 0 .. n {
				x := av[k] - wr[j] * col[k]
				rr += x * x
			}
			assert math.sqrt(rr) / fro(base) < 1e-12, 'scale ${scale}: residual'
		}
	}
	// Entries spanning a huge dynamic range inside one matrix.
	mut m := from_rows(3, 3, [1e-200, 1.0, 0.0, 0.0, 2e-200, 1.0, 1e200, 0.0, 3.0])
	mut wr := []f64{len: 3}
	mut wi := []f64{len: 3}
	mut dv := []f64{len: 1}
	assert dgeev(.left_ev_none, .right_ev_none, 3, mut m, 3, mut wr, mut wi, mut dv, 1, mut
		dv, 1) == 0
	for k in 0 .. 3 {
		assert !math.is_nan(wr[k]) && !math.is_inf(wr[k], 0) && !math.is_nan(wi[k])
	}
}

fn test_dgeev_numpy_fixtures() {
	a5 := from_rows(5, 5, [0.0012, 0.2987, -0.2741, -0.8906, -0.4547, -0.9916, 0.0601, 1.3402,
		-0.4922, -0.6205, 0.4898, 0.3569, 0.1054, -0.9305, -0.0293, 0.6953, -1.3442, -0.4576, -1.9012,
		-1.2895, -1.8417, -0.2351, -1.2674, 0.2713, 0.1568])
	wr5 := [-2.5308513641992825, -0.4579684083995582, -0.4579684083995582, 0.9345440904991977,
		0.9345440904991977]
	wi5 := [0.0, -1.0928084219757597, 1.0928084219757597, -0.2791101787332906, 0.2791101787332906]
	wr, wi := geev_check(5, a5, 'numpy 5x5')
	assert spectrum_dist(5, wr5, wi5, wr, wi) < 1e-12
	a6 := from_rows(6, 6, [-0.1869, -2.5168, -0.5387, -0.0485, 0.1133, -1.5301, -0.4778, -0.9785,
		-0.8088, 1.0609, -0.8075, -0.0325, 0.8844, -0.5836, -0.1117, 0.1105, 0.0638, -1.2251, 0.0761,
		1.3588, -1.5471, 0.8594, 0.1194, -0.6415, 2.0004, 0.7623, -1.1993, 0.0745, 0.5767, -0.1888,
		0.6829, -0.0665, 0.6672, 1.4385, -0.6757, 0.2031])
	wr6 := [-1.163624935353674, -1.163624935353674, -0.13032530405352238, -0.13032530405352238,
		0.6818349148390378, 2.2681655639753515]
	wi6 := [-0.9752286343433688, 0.9752286343433688, -1.6771715115511752, 1.6771715115511752, 0.0,
		0.0]
	wr2, wi2 := geev_check(6, a6, 'numpy 6x6')
	assert spectrum_dist(6, wr6, wi6, wr2, wi2) < 1e-12
}

fn test_dgeev_single_side_jobs() {
	n := 12
	a0 := rand_nonsym(n, 2718)
	mut a := a0.clone()
	mut wr := []f64{len: n}
	mut wi := []f64{len: n}
	mut vl := []f64{len: n * n}
	mut vr := []f64{len: n * n}
	assert dgeev(.left_ev_compute, .right_ev_compute, n, mut a, n, mut wr, mut wi, mut
		vl, n, mut vr, n) == 0
	// Left only.
	mut a1 := a0.clone()
	mut wr1 := []f64{len: n}
	mut wi1 := []f64{len: n}
	mut vl1 := []f64{len: n * n}
	mut dv := []f64{len: 1}
	assert dgeev(.left_ev_compute, .right_ev_none, n, mut a1, n, mut wr1, mut wi1, mut
		vl1, n, mut dv, 1) == 0
	for i in 0 .. n * n {
		assert math.abs(vl1[i] - vl[i]) < 1e-12
	}
	// Right only.
	mut a2 := a0.clone()
	mut wr2 := []f64{len: n}
	mut wi2 := []f64{len: n}
	mut vr2 := []f64{len: n * n}
	assert dgeev(.left_ev_none, .right_ev_compute, n, mut a2, n, mut wr2, mut wi2, mut
		dv, 1, mut vr2, n) == 0
	for i in 0 .. n * n {
		assert math.abs(vr2[i] - vr[i]) < 1e-12
	}
}

fn test_dgeev_argument_errors() {
	mut a := []f64{len: 9}
	mut wr := []f64{len: 3}
	mut wi := []f64{len: 3}
	mut v := []f64{len: 9}
	assert dgeev(.left_ev_none, .right_ev_none, -1, mut a, 3, mut wr, mut wi, mut v, 1, mut
		v, 1) == -3
	assert dgeev(.left_ev_none, .right_ev_none, 3, mut a, 2, mut wr, mut wi, mut v, 1, mut
		v, 1) == -5
	assert dgeev(.left_ev_compute, .right_ev_none, 3, mut a, 3, mut wr, mut wi, mut v, 2, mut
		v, 1) == -9
	assert dgeev(.left_ev_none, .right_ev_compute, 3, mut a, 3, mut wr, mut wi, mut v, 1, mut
		v, 2) == -11
	assert dgeev(.left_ev_none, .right_ev_none, 0, mut a, 1, mut wr, mut wi, mut v, 1, mut
		v, 1) == 0
	// NaN input is rejected.
	mut nan_a := []f64{len: 9}
	nan_a[4] = math.nan()
	assert dgeev(.left_ev_none, .right_ev_none, 3, mut nan_a, 3, mut wr, mut wi, mut v, 1, mut
		v, 1) == -4
}

// ---- dtrevc3 ----

fn test_dtrevc3_selected_matches_all() {
	n := 10
	h, _ := hessenberg_of(n, rand_nonsym(n, 555))
	mut t := h.clone()
	mut z := []f64{len: n * n}
	mut wr := []f64{len: n}
	mut wi := []f64{len: n}
	assert dhseqr(.eigenvalues_and_schur, .schur_hess, n, 1, n, mut t, n, mut wr, mut wi, mut
		z, n) == 0
	mut sel_all := []bool{len: n}
	mut vr_all := []f64{len: n * n}
	mut vl_all := []f64{len: n * n}
	m, info := dtrevc3(.ev_both, .ev_all, mut sel_all, n, t, n, mut vl_all, n, mut vr_all,
		n, n)
	assert info == 0 && m == n
	mut sel := []bool{len: n}
	for k in 0 .. n {
		sel[k] = k % 2 == 0
	}
	mut vr_s := []f64{len: n * n}
	mut vl_s := []f64{len: n * n}
	ms, infos := dtrevc3(.ev_both, .ev_selected, mut sel, n, t, n, mut vl_s, n, mut vr_s,
		n, n)
	assert infos == 0
	mut col := 0
	for k in 0 .. n {
		if !sel[k] {
			continue
		}
		width := if k < n - 1 && t[k + 1 + k * n] != 0 { 2 } else { 1 }
		for w in 0 .. width {
			for r in 0 .. n {
				assert math.abs(vr_s[r + (col + w) * n] - vr_all[r + (k + w) * n]) < 1e-14
				assert math.abs(vl_s[r + (col + w) * n] - vl_all[r + (k + w) * n]) < 1e-14
			}
		}
		col += width
	}
	assert col == ms
}

fn test_dtrevc3_argument_errors() {
	mut sel := []bool{len: 3}
	mut v := []f64{len: 9}
	t := []f64{len: 9}
	_, info := dtrevc3(.ev_right, .ev_all, mut sel, -1, t, 3, mut v, 3, mut v, 3, 3)
	assert info == -4
	_, info2 := dtrevc3(.ev_right, .ev_all, mut sel, 3, t, 2, mut v, 3, mut v, 3, 3)
	assert info2 == -6
	_, info3 := dtrevc3(.ev_right, .ev_all, mut sel, 3, t, 3, mut v, 3, mut v, 3, 2)
	assert info3 == -11
}

// ---- dlaln2 ----

fn test_dlaln2_solves_shifted_systems() {
	mut r := GLcg{
		state: 99
	}
	for _ in 0 .. 200 {
		a := [r.next(), r.next(), r.next(), r.next()] // column-major 2x2
		b := [r.next(), r.next(), r.next(), r.next()] // 2x2 column-major: re (col0), im (col1)
		wr := r.next()
		wi := r.next()
		for ltrans in [false, true] {
			x, scale, _, info := dlaln2(ltrans, 2, 2, 1e-300, 1.0, a, 0, 2, 1.0, 1.0, b, 0,
				2, wr, wi)
			assert info == 0
			// Verify (op(A) − (wr + i wi) I) (xr + i xi) = scale (br + i bi).
			for row in 0 .. 2 {
				mut cr := 0.0
				mut ci := 0.0
				for k in 0 .. 2 {
					aik := if ltrans { a[k + row * 2] } else { a[row + k * 2] }
					mut dr := aik
					mut di := 0.0
					if k == row {
						dr -= wr
						di -= wi
					}
					cr += dr * x[k][0] - di * x[k][1]
					ci += dr * x[k][1] + di * x[k][0]
				}
				assert math.abs(cr - scale * b[row]) < 1e-12
				assert math.abs(ci - scale * b[row + 2]) < 1e-12
			}
		}
	}
}
