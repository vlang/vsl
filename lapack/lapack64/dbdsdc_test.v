module lapack64

import math

// ---- helpers for the divide and conquer tests (column-major) ----

struct DcRng {
mut:
	state u64
}

fn (mut r DcRng) next() f64 {
	r.state = r.state * 6364136223846793005 + 1442695040888963407
	return f64((r.state >> 11) & 0x1fffffffffffff) / f64(u64(1) << 53) * 2.0 - 1.0
}

fn dc_fro(a []f64) f64 {
	mut s := 0.0
	for v in a {
		s += v * v
	}
	return math.sqrt(s)
}

// bd_dense returns the dense n×n matrix of the bidiagonal (d, e).
fn bd_dense(upper bool, n int, d []f64, e []f64) []f64 {
	mut b := []f64{len: n * n}
	for i in 0 .. n {
		b[i + i * n] = d[i]
	}
	for i in 0 .. n - 1 {
		if upper {
			b[i + (i + 1) * n] = e[i]
		} else {
			b[(i + 1) + i * n] = e[i]
		}
	}
	return b
}

fn orth_err(n int, a []f64, rows bool) f64 {
	// rows == false: max|AᵀA-I|; rows == true: max|AAᵀ-I|.
	mut err := 0.0
	for i in 0 .. n {
		for j in 0 .. n {
			mut acc := 0.0
			for l in 0 .. n {
				if rows {
					acc += a[i + l * n] * a[j + l * n]
				} else {
					acc += a[l + i * n] * a[l + j * n]
				}
			}
			if i == j {
				acc -= 1.0
			}
			err = math.max(err, math.abs(acc))
		}
	}
	return err
}

// bd_check runs dbdsdc_sml on (d, e) and verifies the invariants against the
// QR iteration. It returns the largest scaled error observed.
fn bd_check(upper bool, n int, d0 []f64, e0 []f64, sml int, label string) f64 {
	uplo := if upper { MatrixType.upper_tri } else { MatrixType.lower_tri }
	b := bd_dense(upper, n, d0, e0)
	mut d := d0.clone()
	mut e := e0.clone()
	mut u := []f64{len: n * n, init: f64(99)}
	mut vt := []f64{len: n * n, init: f64(99)}
	info := dbdsdc_sml(uplo, .vectors, n, mut d, mut e, mut u, n, mut vt, n, sml)
	assert info == 0, '${label}: info=${info}'

	// Reference values from the QR iteration.
	mut dr := d0.clone()
	mut er := e0.clone()
	mut dummy := []f64{len: 1}
	assert dbdsqr(uplo, n, 0, 0, 0, mut dr, mut er, mut dummy, 1, mut dummy, 1, mut dummy,
		1) == 0
	smax := if n > 0 { dr[0] } else { 0.0 }
	bn := dc_fro(b)
	tolf := 2e-14 * f64(math.max(n, 8)) + 1e-15
	mut worst := 0.0
	for i in 0 .. n {
		assert d[i] >= 0, '${label}: negative singular value'
		if i > 0 {
			assert d[i - 1] >= d[i], '${label}: not sorted at ${i}'
		}
		ev := math.abs(d[i] - dr[i]) / (smax + 1e-300)
		worst = math.max(worst, ev)
		assert ev <= tolf, '${label}: sigma[${i}] ${d[i]} vs ${dr[i]} (err ${ev} > ${tolf})'
	}
	// Reconstruction.
	mut rec := 0.0
	for j in 0 .. n {
		for i in 0 .. n {
			mut acc := 0.0
			for l in 0 .. n {
				acc += u[i + l * n] * d[l] * vt[l + j * n]
			}
			rec = math.max(rec, math.abs(b[i + j * n] - acc))
		}
	}
	if bn > 0 {
		worst = math.max(worst, rec / bn)
		assert rec / bn <= tolf, '${label}: reconstruction ${rec / bn} > ${tolf}'
	}
	eu := orth_err(n, u, false)
	ev := orth_err(n, vt, true)
	worst = math.max(worst, math.max(eu, ev))
	assert eu <= tolf, '${label}: |UtU-I|=${eu} > ${tolf}'
	assert ev <= tolf, '${label}: |VtV-I|=${ev} > ${tolf}'
	return worst
}

fn rand_bd(n int, seed u64) ([]f64, []f64) {
	mut r := DcRng{
		state: seed
	}
	mut d := []f64{len: n}
	mut e := []f64{len: if n > 0 { n - 1 } else { 0 }}
	for i in 0 .. n {
		d[i] = r.next()
	}
	for i in 0 .. n - 1 {
		e[i] = r.next()
	}
	return d, e
}

// ---- tests ----

fn test_dlamrg() {
	// Two ascending lists.
	a := [1.0, 4, 7, 2, 3, 9]
	mut idx := []int{len: 6}
	dlamrg(3, 3, a, 1, 1, mut idx)
	assert idx == [1, 4, 5, 2, 3, 6]
	// Ascending then descending.
	b := [1.0, 4, 7, 9, 3, 2]
	dlamrg(3, 3, b, 1, -1, mut idx)
	mut prev := -1.0
	for k in idx {
		assert b[k - 1] >= prev
		prev = b[k - 1]
	}
	// Empty halves.
	mut idx2 := []int{len: 3}
	dlamrg(0, 3, [1.0, 2, 3], 1, 1, mut idx2)
	assert idx2 == [1, 2, 3]
	dlamrg(3, 0, [3.0, 2, 1], -1, 1, mut idx2)
	assert idx2 == [3, 2, 1]
}

fn test_dlasdt() {
	for n in [26, 50, 51, 52, 100, 101, 200, 1000] {
		mut inode := []int{len: 2 * n + 1}
		mut ndiml := []int{len: 2 * n + 1}
		mut ndimr := []int{len: 2 * n + 1}
		lvl, nd := dlasdt(n, mut inode, mut ndiml, mut ndimr, 25)
		if n > 25 {
			assert nd == (1 << lvl) - 1
		}
		// Every row is a centre of exactly one node, or lies in a leaf
		// subproblem; leaves have at most 25 rows.
		mut covered := []int{len: n + 2}
		for i in 0 .. nd {
			covered[inode[i]]++
			assert inode[i] >= 1 && inode[i] <= n
			if i >= (nd + 1) / 2 - 1 {
				assert ndiml[i] <= 25 && ndimr[i] <= 25, 'n=${n} leaf ${i} sizes ${ndiml[i]} ${ndimr[i]}'
				for r in inode[i] - ndiml[i] .. inode[i] {
					covered[r]++
				}
				for r in inode[i] + 1 .. inode[i] + ndimr[i] + 1 {
					covered[r]++
				}
			}
		}
		for r in 1 .. n + 1 {
			assert covered[r] == 1, 'n=${n} row ${r} covered ${covered[r]} times'
		}
	}
}

// sec_resid evaluates the secular function at sigma using the accurate
// differences returned by dlasd4 (delta, work).
fn sec_resid(n int, z []f64, delta []f64, work []f64, rho f64) (f64, f64) {
	mut w := 1.0 / rho
	mut mag := 1.0 / rho
	for j in 0 .. n {
		t := z[j] * z[j] / (delta[j] * work[j])
		w += t
		mag += math.abs(t)
	}
	return w, mag
}

fn secular_case(n int, d []f64, z_in []f64, rho f64, label string) {
	// z is normalised.
	mut zz := 0.0
	for v in z_in {
		zz += v * v
	}
	mut z := z_in.clone()
	for i in 0 .. n {
		z[i] /= math.sqrt(zz)
	}
	mut prev := 0.0
	for i in 1 .. n + 1 {
		mut delta := []f64{len: n}
		mut work := []f64{len: n}
		sigma, info := dlasd4(n, i, d, z, mut delta, rho, mut work)
		assert info == 0, '${label}: dlasd4 info=${info} i=${i}'
		// Interlacing.
		assert sigma >= d[i - 1], '${label}: sigma[${i}]=${sigma} < d=${d[i - 1]}'
		if i < n {
			assert sigma <= d[i], '${label}: sigma[${i}]=${sigma} > d[i]=${d[i]}'
		} else {
			assert sigma * sigma <= d[n - 1] * d[n - 1] + rho * (1 + 1e-14), '${label}: top root too large'
		}
		assert sigma >= prev
		prev = sigma
		// delta and work are consistent with sigma.
		for j in 0 .. n {
			assert math.abs(delta[j] - (d[j] - sigma)) <= 1e-13 * (math.abs(d[j]) + sigma), '${label}: delta mismatch'
			assert math.abs(work[j] - (d[j] + sigma)) <= 1e-13 * (math.abs(d[j]) + sigma), '${label}: work mismatch'
		}
		w, mag := sec_resid(n, z, delta, work, rho)
		assert math.abs(w) <= 64.0 * dlamch_e * mag * f64(n), '${label}: root ${i} residual ${w} (mag ${mag})'
	}
}

fn test_dlasd5_two_by_two() {
	mut r := DcRng{
		state: 77
	}
	for trial in 0 .. 200 {
		d0 := math.abs(r.next()) * 2.0
		gap := math.abs(r.next()) + 1e-3 * f64(trial % 5 + 1)
		d := [d0, d0 + gap]
		z := [r.next() + 1.5, r.next() - 1.5]
		rho := math.abs(r.next()) + 0.1
		mut zz := 0.0
		for v in z {
			zz += v * v
		}
		mut zn := [z[0] / math.sqrt(zz), z[1] / math.sqrt(zz)]
		for i in 1 .. 3 {
			mut delta := []f64{len: 2}
			mut work := []f64{len: 2}
			sigma := dlasd5(i, d, zn, mut delta, rho, mut work)
			w, mag := sec_resid(2, zn, delta, work, rho)
			assert math.abs(w) <= 64.0 * dlamch_e * mag, 'trial ${trial} i=${i}: residual ${w} mag ${mag}'
			assert sigma > d[i - 1]
			if i == 1 {
				assert sigma < d[1]
			}
		}
	}
}

fn test_dlasd4_secular_equation() {
	mut r := DcRng{
		state: 12345
	}
	// Random well separated poles.
	for n in [3, 4, 5, 8, 16, 33, 100] {
		mut d := []f64{len: n}
		mut z := []f64{len: n}
		mut acc := 0.0
		for i in 0 .. n {
			if i > 0 {
				acc += math.abs(r.next()) + 0.05
			}
			d[i] = acc
			z[i] = r.next() + 1.2
		}
		secular_case(n, d, z, 0.5 + math.abs(r.next()), 'random n=${n}')
	}
	// Clustered poles: gaps of 1e-8 relative.
	for n in [5, 20, 60] {
		mut d := []f64{len: n}
		mut z := []f64{len: n}
		for i in 0 .. n {
			d[i] = 1.0 + f64(i) * 1e-8
			z[i] = 0.3 + 0.1 * r.next()
		}
		d[0] = 0.0
		secular_case(n, d, z, 2.0, 'clustered n=${n}')
	}
	// Geometrically graded poles with tiny weights.
	for n in [6, 30, 70] {
		mut d := []f64{len: n}
		mut z := []f64{len: n}
		for i in 0 .. n {
			d[i] = math.pow(1.5, f64(i)) * 1e-3
			z[i] = 1.0 + math.pow(0.7, f64(i))
		}
		d[0] = 0.0
		secular_case(n, d, z, 1.0, 'graded n=${n}')
	}
	// One huge weight on a single pole and a tiny rho.
	mut dd := [0.0, 1.0, 2.0, 3.0, 4.0]
	mut zz := [1e-6, 1e-6, 1.0, 1e-6, 1e-6]
	secular_case(5, dd, zz, 1e-8, 'spike')
	secular_case(5, dd, zz, 1e6, 'spike big rho')
	// n = 1 and n = 2 are closed forms.
	mut delta := []f64{len: 1}
	mut work := []f64{len: 1}
	s1, i1 := dlasd4(1, 1, [3.0], [1.0], mut delta, 16.0, mut work)
	assert i1 == 0 && math.abs(s1 - 5.0) < 1e-15
}

fn test_dbdsdc_matches_dbdsqr_random() {
	// Sizes straddling the production crossover and a small crossover that
	// forces several levels of recursion.
	mut worst := 0.0
	for n in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 15, 20, 24, 25, 26, 27, 30, 40, 50, 51, 52, 60,
		75, 99, 100, 101, 128, 150, 199, 200] {
		for upper in [true, false] {
			d, e := rand_bd(n, u64(n) * 7919 + (if upper { 1 } else { 2 }))
			w1 := bd_check(upper, n, d, e, smlsiz, 'random n=${n} upper=${upper}')
			w2 := bd_check(upper, n, d, e, 4, 'random sml=4 n=${n} upper=${upper}')
			worst = math.max(worst, math.max(w1, w2))
		}
	}
	eprintln('dbdsdc random worst scaled error: ${worst}')
}

fn test_dbdsdc_every_size_1_to_200() {
	for n in 1 .. 201 {
		d, e := rand_bd(n, u64(1000 + n))
		bd_check(true, n, d, e, smlsiz, 'sweep n=${n}')
		if n % 7 == 0 {
			bd_check(false, n, d, e, smlsiz, 'sweep lower n=${n}')
		}
	}
}

fn test_dbdsdc_clustered() {
	for n in [10, 26, 40, 77, 120, 200] {
		// All diagonal entries nearly equal, tiny off-diagonals.
		mut r := DcRng{
			state: u64(n) + 5
		}
		mut d := []f64{len: n}
		mut e := []f64{len: n - 1}
		for i in 0 .. n {
			d[i] = 1.0 + 1e-10 * r.next()
		}
		for i in 0 .. n - 1 {
			e[i] = 1e-9 * r.next()
		}
		bd_check(true, n, d, e, smlsiz, 'clustered tiny e n=${n}')
		bd_check(true, n, d, e, 4, 'clustered tiny e sml=4 n=${n}')
		// Exactly repeated diagonal with O(1) coupling (Toeplitz-like).
		for i in 0 .. n {
			d[i] = 2.0
		}
		for i in 0 .. n - 1 {
			e[i] = 1.0
		}
		bd_check(true, n, d, e, smlsiz, 'toeplitz n=${n}')
		bd_check(false, n, d, e, 4, 'toeplitz lower sml=4 n=${n}')
		// Few distinct values repeated many times.
		for i in 0 .. n {
			d[i] = [1.0, 2.0, 3.0][i % 3]
		}
		for i in 0 .. n - 1 {
			e[i] = 0.0
		}
		bd_check(true, n, d, e, smlsiz, 'repeated values n=${n}')
		bd_check(true, n, d, e, 5, 'repeated values sml=5 n=${n}')
	}
}

fn test_dbdsdc_graded() {
	for n in [10, 30, 64, 100, 150] {
		mut d := []f64{len: n}
		mut e := []f64{len: n - 1}
		for i in 0 .. n {
			d[i] = math.pow(0.8, f64(i))
		}
		for i in 0 .. n - 1 {
			e[i] = 0.5 * math.pow(0.8, f64(i))
		}
		bd_check(true, n, d, e, smlsiz, 'graded decreasing n=${n}')
		bd_check(false, n, d, e, 4, 'graded lower sml=4 n=${n}')
		// Increasing grading.
		mut d2 := []f64{len: n}
		mut e2 := []f64{len: n - 1}
		for i in 0 .. n {
			d2[i] = math.pow(0.8, f64(n - 1 - i))
		}
		for i in 0 .. n - 1 {
			e2[i] = 0.5 * math.pow(0.8, f64(n - 1 - i))
		}
		bd_check(true, n, d2, e2, smlsiz, 'graded increasing n=${n}')
		// Wild dynamic range (singular values from 1 down to 1e-30 and below).
		for i in 0 .. n {
			d[i] = math.pow(10.0, -f64(i) * 0.7)
		}
		for i in 0 .. n - 1 {
			e[i] = 0.3 * math.pow(10.0, -f64(i) * 0.7)
		}
		bd_check(true, n, d, e, smlsiz, 'wide range n=${n}')
		bd_check(true, n, d, e, 6, 'wide range sml=6 n=${n}')
	}
}

fn test_dbdsdc_zeros_and_special() {
	for n in [2, 5, 26, 60] {
		z := []f64{len: n}
		ze := []f64{len: n - 1}
		bd_check(true, n, z, ze, smlsiz, 'zero n=${n}')
		bd_check(true, n, z, ze, 4, 'zero sml=4 n=${n}')
		// Zero diagonal block in the middle.
		mut d, mut e := rand_bd(n, 99)
		for i in n / 3 .. 2 * n / 3 {
			d[i] = 0.0
			if i < n - 1 {
				e[i] = 0.0
			}
		}
		bd_check(true, n, d, e, smlsiz, 'zero block n=${n}')
		bd_check(true, n, d, e, 4, 'zero block sml=4 n=${n}')
		bd_check(false, n, d, e, 4, 'zero block lower sml=4 n=${n}')
		// Diagonal (e = 0) with negative entries.
		mut dn, mut en := rand_bd(n, 5)
		for i in 0 .. n - 1 {
			en[i] = 0.0
		}
		bd_check(true, n, dn, en, smlsiz, 'diagonal n=${n}')
		bd_check(true, n, dn, en, 4, 'diagonal sml=4 n=${n}')
		// Identity.
		for i in 0 .. n {
			dn[i] = 1.0
		}
		bd_check(true, n, dn, en, 4, 'identity n=${n}')
		// Tiny and huge scalings of a random matrix.
		mut ds, mut es := rand_bd(n, 31)
		for i in 0 .. n {
			ds[i] *= 1e-290
		}
		for i in 0 .. n - 1 {
			es[i] *= 1e-290
		}
		bd_check(true, n, ds, es, 4, 'tiny n=${n}')
		for i in 0 .. n {
			ds[i] *= 1e290
			ds[i] *= 1e290
		}
		for i in 0 .. n - 1 {
			es[i] *= 1e290
			es[i] *= 1e290
		}
		bd_check(true, n, ds, es, 4, 'huge n=${n}')
	}
}

fn test_dbdsdc_values_only_and_args() {
	for n in [1, 2, 10, 40, 120] {
		d0, e0 := rand_bd(n, 4242)
		mut d := d0.clone()
		mut e := e0.clone()
		mut dummy := []f64{len: 1}
		assert dbdsdc(.upper_tri, .values_only, n, mut d, mut e, mut dummy, 1, mut dummy,
			1) == 0
		mut dr := d0.clone()
		mut er := e0.clone()
		assert dbdsqr(.upper_tri, n, 0, 0, 0, mut dr, mut er, mut dummy, 1, mut dummy,
			1, mut dummy, 1) == 0
		for i in 0 .. n {
			assert math.abs(d[i] - dr[i]) <= 1e-13 * dr[0]
		}
	}
	mut d := [1.0, 2.0]
	mut e := [0.5]
	mut u := []f64{len: 4}
	mut vt := []f64{len: 4}
	assert dbdsdc(.upper_tri, .vectors, 2, mut d, mut e, mut u, 1, mut vt, 2) == -7
	assert dbdsdc(.upper_tri, .vectors, 2, mut d, mut e, mut u, 2, mut vt, 1) == -9
	assert dbdsdc(.upper_tri, .vectors, -1, mut d, mut e, mut u, 2, mut vt, 2) == -3
	assert dbdsdc(.upper_tri, .vectors, 0, mut d, mut e, mut u, 1, mut vt, 1) == 0
}

fn test_dlasdq_square_and_nonsquare() {
	for n in [1, 2, 3, 5, 9, 20] {
		for cfg in [[1, 0], [1, 1], [0, 0]] {
			upper := cfg[0] == 1
			sqre := cfg[1]
			d0, e0 := rand_bd(n + 1, u64(n * 13 + cfg[0] * 3 + cfg[1]))
			// B is n x (n+sqre) upper, or n x n lower
			cols := n + sqre
			mut b := []f64{len: n * cols}
			for i in 0 .. n {
				b[i + i * n] = d0[i]
			}
			for i in 0 .. n - 1 + sqre {
				if upper {
					b[i + (i + 1) * n] = e0[i]
				} else {
					b[(i + 1) + i * n] = e0[i]
				}
			}
			mut d := d0[..n].clone()
			mut e := e0.clone()
			mut vt := []f64{len: cols * cols}
			mut u := []f64{len: n * n}
			for i in 0 .. cols {
				vt[i + i * cols] = 1.0
			}
			for i in 0 .. n {
				u[i + i * n] = 1.0
			}
			mut dummy := []f64{len: 1}
			uplo := if upper { MatrixType.upper_tri } else { MatrixType.lower_tri }
			info := dlasdq(uplo, sqre, n, cols, n, 0, mut d, mut e, mut vt, cols, mut u,
				n, mut dummy, 1)
			assert info == 0, 'dlasdq n=${n} upper=${upper} sqre=${sqre}: info=${info}'
			for i in 1 .. n {
				assert d[i - 1] <= d[i], 'dlasdq not ascending'
			}
			mut err := 0.0
			for j in 0 .. cols {
				for i in 0 .. n {
					mut acc := 0.0
					for l in 0 .. n {
						acc += u[i + l * n] * d[l] * vt[l + j * cols]
					}
					err = math.max(err, math.abs(b[i + j * n] - acc))
				}
			}
			assert err <= 1e-13, 'dlasdq n=${n} upper=${upper} sqre=${sqre}: reconstruction ${err}'
			assert orth_err(n, u, false) <= 1e-13
			assert orth_err(cols, vt, true) <= 1e-13
		}
	}
}
