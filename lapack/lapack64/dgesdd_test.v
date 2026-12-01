module lapack64

import math

// ---- helpers (column-major) ----

struct SddRng {
mut:
	state u64
}

fn (mut r SddRng) next() f64 {
	r.state = r.state * 6364136223846793005 + 1442695040888963407
	return f64((r.state >> 11) & 0x1fffffffffffff) / f64(u64(1) << 53) * 2.0 - 1.0
}

fn sdd_rand(m int, n int, seed u64) []f64 {
	mut r := SddRng{
		state: seed
	}
	mut a := []f64{len: m * n}
	for i in 0 .. m * n {
		a[i] = r.next()
	}
	return a
}

fn sdd_rows(m int, n int, rows []f64) []f64 {
	mut a := []f64{len: m * n}
	for i in 0 .. m {
		for j in 0 .. n {
			a[i + j * m] = rows[i * n + j]
		}
	}
	return a
}

fn sdd_fro(a []f64) f64 {
	mut s := 0.0
	for v in a {
		s += v * v
	}
	return math.sqrt(s)
}

// sdd_rotate mixes the rows and columns of the n×n matrix a with fixed Givens
// rotations (to hide a diagonal structure).
fn sdd_rotate(n int, mut a []f64, angle f64) {
	for p in 0 .. n - 1 {
		cs := math.cos(angle * f64(p + 1))
		sn := math.sin(angle * f64(p + 1))
		for k in 0 .. n {
			t1 := a[p + k * n]
			t2 := a[p + 1 + k * n]
			a[p + k * n] = cs * t1 - sn * t2
			a[p + 1 + k * n] = sn * t1 + cs * t2
		}
		for k in 0 .. n {
			t1 := a[k + p * n]
			t2 := a[k + (p + 1) * n]
			a[k + p * n] = cs * t1 + sn * t2
			a[k + (p + 1) * n] = -sn * t1 + cs * t2
		}
	}
}

// sdd_check runs dgesdd with the given job, verifies the invariants (sorted
// non-negative values, reconstruction, orthonormal factors) and returns the
// singular values. nb/nx are passed to dgesdd_blocked (0 selects defaults).
fn sdd_check(jobz SVDJob, m int, n int, a []f64, label string, nb int, nx int) []f64 {
	k := math.min(m, n)
	tolf := 1e-13 * f64(math.max(m, n)) + 1e-15
	mut w := a.clone()
	mut s := []f64{len: k, init: f64(-1)}
	cu := if jobz == .svd_all { m } else { k }
	rv := if jobz == .svd_all { n } else { k }
	mut u := []f64{len: m * cu}
	mut vt := []f64{len: rv * n}
	info := dgesdd_blocked(jobz, m, n, mut w, m, s, mut u, m, mut vt, rv, nb, nx)
	assert info == 0, '${label}: info=${info}'
	for i in 0 .. k {
		assert s[i] >= 0, '${label}: negative singular value'
		if i > 0 {
			assert s[i - 1] >= s[i], '${label}: not sorted'
		}
	}
	// reconstruction
	an := sdd_fro(a)
	mut err := 0.0
	for j in 0 .. n {
		for i in 0 .. m {
			mut acc := 0.0
			for l in 0 .. k {
				acc += u[i + l * m] * s[l] * vt[l + j * rv]
			}
			d := a[i + j * m] - acc
			err += d * d
		}
	}
	err = math.sqrt(err)
	if an > 0 {
		assert err / an <= tolf, '${label}: reconstruction ${err / an} > ${tolf}'
	} else {
		assert err == 0, '${label}: zero matrix reconstruction'
	}
	// orthonormal columns of U (cu of them) and rows of Vᵀ (rv of them)
	mut eu := 0.0
	for i in 0 .. cu {
		for j in 0 .. cu {
			mut acc := 0.0
			for l in 0 .. m {
				acc += u[l + i * m] * u[l + j * m]
			}
			if i == j {
				acc -= 1.0
			}
			eu = math.max(eu, math.abs(acc))
		}
	}
	assert eu <= tolf, '${label}: |UtU-I|=${eu}'
	mut ev := 0.0
	for i in 0 .. rv {
		for j in 0 .. rv {
			mut acc := 0.0
			for l in 0 .. n {
				acc += vt[i + l * rv] * vt[j + l * rv]
			}
			if i == j {
				acc -= 1.0
			}
			ev = math.max(ev, math.abs(acc))
		}
	}
	assert ev <= tolf, '${label}: |VtV-I|=${ev}'
	return s
}

// sdd_vs_gesvd compares the values with dgesvd (absolute error relative to
// the largest value, which is what both algorithms guarantee).
fn sdd_vs_gesvd(m int, n int, a []f64, s []f64, label string) {
	k := math.min(m, n)
	mut w := a.clone()
	mut sr := []f64{len: k}
	mut dummy := []f64{len: 1}
	assert dgesvd(.svd_none, .svd_none, m, n, mut w, m, sr, mut dummy, 1, mut dummy, 1,
		[]f64{}) == 0
	tolv := 1e-13 * f64(math.max(m, n))
	for i in 0 .. k {
		assert math.abs(s[i] - sr[i]) <= tolv * (sr[0] + 1e-300), '${label}: sigma[${i}] ${s[i]} vs dgesvd ${sr[i]}'
	}
}

fn sdd_all(m int, n int, a []f64, label string) {
	sa := sdd_check(.svd_all, m, n, a, '${label} A', 0, 0)
	sdd_vs_gesvd(m, n, a, sa, '${label} A')
	ss := sdd_check(.svd_store, m, n, a, '${label} S', 0, 0)
	sdd_vs_gesvd(m, n, a, ss, '${label} S')
	// Force the blocked reductions.
	sb := sdd_check(.svd_all, m, n, a, '${label} blocked', 4, 4)
	sdd_vs_gesvd(m, n, a, sb, '${label} blocked')
	// Values only.
	mut w := a.clone()
	k := math.min(m, n)
	mut sn := []f64{len: k}
	mut dummy := []f64{len: 1}
	assert dgesdd(.svd_none, m, n, mut w, m, sn, mut dummy, 1, mut dummy, 1) == 0, '${label} N'
	sdd_vs_gesvd(m, n, a, sn, '${label} N')
}

// ---- tests ----

fn test_dgesdd_known_values_numpy() {
	s := sdd_check(.svd_all, 2, 2, sdd_rows(2, 2, [1.0, 2, 3, 4]), '2x2', 0, 0)
	assert math.abs(s[0] - 5.464985704219043) < 1e-14
	assert math.abs(s[1] - 0.36596619062625746) < 1e-14

	mut h := []f64{len: 16}
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			h[i + j * 4] = 1.0 / f64(i + j + 1)
		}
	}
	sh := sdd_check(.svd_all, 4, 4, h, 'hilbert4', 0, 0)
	exp := [1.5002142800592426e+00, 1.6914122022145012e-01, 6.7382736057607483e-03,
		9.6702304022603259e-05]
	for i in 0 .. 4 {
		assert math.abs(sh[i] - exp[i]) <= 1e-12 * exp[i], 'hilbert sigma ${i}: ${sh[i]} vs ${exp[i]}'
	}
	st := sdd_check(.svd_all, 4, 3, sdd_rows(4, 3, [1.0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
		'tall rank2', 0, 0)
	assert math.abs(st[0] - 2.5462407436036393e+01) < 1e-13 * 25.5
	assert math.abs(st[1] - 1.2906616757612330e+00) < 1e-13 * 25.5
	assert st[2] < 1e-13 * 25.5
	sw := sdd_check(.svd_all, 2, 5, sdd_rows(2, 5, [2.0, 0, 1, -1, 3, 1, 4, 0, 2, -2]), 'wide',
		0, 0)
	assert math.abs(sw[0] - 5.273542421931075) < 1e-13
	assert math.abs(sw[1] - 3.4913822941770993) < 1e-13
}

fn test_dgesdd_random_shapes() {
	// Shapes on both sides of the QR threshold (m >= 11n/6) and of the
	// divide and conquer crossover (n > 25).
	shapes := [[1, 1], [1, 2], [2, 1], [1, 7], [7, 1], [2, 2], [3, 3], [5, 5], [8, 8], [16, 16],
		[25, 25], [26, 26], [40, 40], [6, 3], [10, 4], [9, 8], [3, 6], [4, 10], [8, 9], [30, 7],
		[7, 30], [50, 20], [20, 50], [33, 1], [1, 33], [60, 40], [40, 60], [100, 30], [30, 100],
		[55, 30], [56, 30], [90, 50], [64, 64], [70, 69], [69, 70]]
	for sh in shapes {
		m := sh[0]
		n := sh[1]
		sdd_all(m, n, sdd_rand(m, n, u64(m * 1000 + n + 7)), '${m}x${n}')
	}
}

fn test_dgesdd_larger_sizes() {
	for sh in [[100, 100], [130, 130], [200, 90], [90, 200], [150, 149]] {
		m := sh[0]
		n := sh[1]
		a := sdd_rand(m, n, u64(m * 31 + n))
		s := sdd_check(.svd_all, m, n, a, '${m}x${n}', 0, 0)
		sdd_vs_gesvd(m, n, a, s, '${m}x${n}')
	}
}

fn test_dgesdd_trivial_matrices() {
	s := sdd_check(.svd_all, 1, 1, [-3.5], '1x1 neg', 0, 0)
	assert s[0] == 3.5
	z := sdd_check(.svd_all, 4, 3, []f64{len: 12}, 'zero', 0, 0)
	for v in z {
		assert v == 0
	}
	zb := sdd_check(.svd_all, 40, 40, []f64{len: 1600}, 'zero 40', 0, 0)
	for v in zb {
		assert v == 0
	}
	for n in [5, 30, 64] {
		mut id := []f64{len: n * n}
		for i in 0 .. n {
			id[i + i * n] = 1.0
		}
		si := sdd_check(.svd_all, n, n, id, 'identity ${n}', 0, 0)
		for v in si {
			assert math.abs(v - 1.0) < 1e-14
		}
	}
	// diagonal with mixed signs and unsorted
	mut dg := []f64{len: 16}
	dvals := [3.0, -7.0, 0.5, 2.0]
	for i in 0 .. 4 {
		dg[i + i * 4] = dvals[i]
	}
	sd := sdd_check(.svd_all, 4, 4, dg, 'diagonal', 0, 0)
	exp := [7.0, 3.0, 2.0, 0.5]
	for i in 0 .. 4 {
		assert math.abs(sd[i] - exp[i]) < 1e-14
	}
	// larger diagonal
	n := 50
	mut dl := []f64{len: n * n}
	mut r := SddRng{
		state: 8
	}
	mut vals := []f64{len: n}
	for i in 0 .. n {
		vals[i] = r.next() * 5.0
		dl[i + i * n] = vals[i]
	}
	sl := sdd_check(.svd_all, n, n, dl, 'diagonal 50', 0, 0)
	mut av := vals.map(math.abs(it))
	av.sort(a > b)
	for i in 0 .. n {
		assert math.abs(sl[i] - av[i]) < 1e-13, 'diag sigma ${i}'
	}
	// rank one outer product
	for sh in [[6, 5], [60, 50]] {
		m := sh[0]
		nn := sh[1]
		mut r1 := []f64{len: m * nn}
		for i in 0 .. m {
			for j in 0 .. nn {
				r1[i + j * m] = f64(i + 1) * f64(j + 2) / f64(m * nn)
			}
		}
		s1 := sdd_check(.svd_all, m, nn, r1, 'rank1 ${m}x${nn}', 0, 0)
		sdd_vs_gesvd(m, nn, r1, s1, 'rank1')
		for i in 1 .. nn {
			assert s1[i] <= 1e-13 * s1[0]
		}
	}
}

fn test_dgesdd_rank_deficient_and_clustered() {
	// rank r matrices of several shapes
	for cfg in [[12, 10, 3], [80, 60, 5], [60, 80, 7], [100, 40, 20], [45, 45, 1]] {
		m := cfg[0]
		n := cfg[1]
		rk := cfg[2]
		b := sdd_rand(m, rk, 11)
		c := sdd_rand(rk, n, 12)
		mut a := []f64{len: m * n}
		for i in 0 .. m {
			for j in 0 .. n {
				mut acc := 0.0
				for l in 0 .. rk {
					acc += b[i + l * m] * c[l + j * rk]
				}
				a[i + j * m] = acc
			}
		}
		s := sdd_check(.svd_all, m, n, a, 'rank${rk} ${m}x${n}', 0, 0)
		sdd_vs_gesvd(m, n, a, s, 'rank${rk} ${m}x${n}')
		for i in rk .. math.min(m, n) {
			assert s[i] <= 1e-13 * s[0] * f64(math.max(m, n)), 'rank${rk} ${m}x${n} sigma[${i}]=${s[i]}'
		}
	}
	// clustered singular values: repeated values rotated by Givens sequences
	for n in [8, 30, 60, 90] {
		mut dg := []f64{len: n * n}
		mut vals := []f64{len: n}
		for i in 0 .. n {
			vals[i] = [1.0, 1.0 + 1e-10, 2.0, 1e-3, 2.0, 1.0][i % 6]
			dg[i + i * n] = vals[i]
		}
		sdd_rotate(n, mut dg, 0.3)
		sc := sdd_check(.svd_all, n, n, dg, 'clustered ${n}', 0, 0)
		mut expc := vals.clone()
		expc.sort(a > b)
		for i in 0 .. n {
			assert math.abs(sc[i] - expc[i]) <= 1e-13 * f64(n), 'clustered ${n} sigma ${i}: ${sc[i]} vs ${expc[i]}'
		}
	}
	// all singular values equal (scaled orthogonal matrix)
	n := 40
	mut q := []f64{len: n * n}
	for i in 0 .. n {
		q[i + i * n] = 3.0
	}
	sdd_rotate(n, mut q, 0.9)
	sq := sdd_check(.svd_all, n, n, q, 'scaled orthogonal', 0, 0)
	for v in sq {
		assert math.abs(v - 3.0) <= 1e-13
	}
}

fn test_dgesdd_tiny_and_huge_scales() {
	for scale in [1e-300, 1e-200, 1e-150, 1e150, 1e200, 1e300] {
		for sh in [[6, 4], [60, 40], [40, 60]] {
			m := sh[0]
			n := sh[1]
			k := math.min(m, n)
			base := sdd_rand(m, n, 99)
			mut a := base.clone()
			for i in 0 .. a.len {
				a[i] *= scale
			}
			mut w := a.clone()
			mut s := []f64{len: k}
			mut uu := []f64{len: m * m}
			mut vv := []f64{len: n * n}
			assert dgesdd(.svd_all, m, n, mut w, m, s, mut uu, m, mut vv, n) == 0, 'scale ${scale}'
			mut w0 := base.clone()
			mut sref := []f64{len: k}
			mut dummy := []f64{len: 1}
			assert dgesdd(.svd_none, m, n, mut w0, m, sref, mut dummy, 1, mut dummy, 1) == 0
			for i in 0 .. k {
				assert math.abs(s[i] / scale - sref[i]) <= 1e-13 * sref[0], 'scale ${scale} sigma ${i}'
			}
			// reconstruction of the unscaled matrix
			mut err := 0.0
			for j in 0 .. n {
				for i in 0 .. m {
					mut acc := 0.0
					for l in 0 .. k {
						acc += uu[i + l * m] * (s[l] / scale) * vv[l + j * n]
					}
					err = math.max(err, math.abs(base[i + j * m] - acc))
				}
			}
			assert err <= 1e-12, 'scale ${scale} ${m}x${n} recon ${err}'
		}
	}
}

fn test_dgesdd_graded() {
	// Widely varying singular values in one matrix (graded diagonal, rotated).
	for n in [6, 30, 60] {
		mut a := []f64{len: n * n}
		mut vals := []f64{len: n}
		for i in 0 .. n {
			vals[i] = 1e8 * math.pow(10.0, -f64(i) * 20.0 / f64(n))
			a[i + i * n] = vals[i]
		}
		sdd_rotate(n, mut a, 0.7)
		s := sdd_check(.svd_all, n, n, a, 'graded ${n}', 0, 0)
		for i in 0 .. n {
			// determined to eps*sigma_max absolutely
			assert math.abs(s[i] - vals[i]) <= 1e-15 * vals[0] * f64(4 * n), 'graded ${n} sigma ${i}: ${s[i]} vs ${vals[i]}'
		}
	}
	// Graded rows and columns of a random matrix.
	for sh in [[40, 40], [60, 35], [35, 60]] {
		m := sh[0]
		n := sh[1]
		mut a := sdd_rand(m, n, 5)
		for j in 0 .. n {
			for i in 0 .. m {
				a[i + j * m] *= math.pow(10.0, -f64(i) * 0.2) * math.pow(10.0, -f64(j) * 0.1)
			}
		}
		s := sdd_check(.svd_all, m, n, a, 'graded random ${m}x${n}', 0, 0)
		sdd_vs_gesvd(m, n, a, s, 'graded random ${m}x${n}')
	}
}

fn test_dgesdd_job_variants_agree() {
	for sh in [[7, 4], [4, 7], [5, 5], [20, 6], [6, 20], [60, 40], [40, 60], [90, 30], [30, 90],
		[50, 50]] {
		m := sh[0]
		n := sh[1]
		k := math.min(m, n)
		a := sdd_rand(m, n, u64(m * 31 + n))
		sref := sdd_check(.svd_all, m, n, a, 'ref ${m}x${n}', 0, 0)
		// 'S': the first k columns / rows agree with 'A' up to sign and
		// conditioning; check by reconstruction and values.
		ss := sdd_check(.svd_store, m, n, a, 'S ${m}x${n}', 0, 0)
		for i in 0 .. k {
			assert math.abs(ss[i] - sref[i]) <= 1e-13 * sref[0] * f64(math.max(m, n))
		}
		// 'O': U (m >= n) or Vᵀ (m < n) overwrites a.
		mut w := a.clone()
		mut s := []f64{len: k}
		mut u := []f64{len: m * m}
		mut vt := []f64{len: n * n}
		assert dgesdd(.svd_overwrite, m, n, mut w, m, s, mut u, m, mut vt, n) == 0
		mut err := 0.0
		for j in 0 .. n {
			for i in 0 .. m {
				mut acc := 0.0
				for l in 0 .. k {
					if m >= n {
						acc += w[i + l * m] * s[l] * vt[l + j * n]
					} else {
						acc += u[i + l * m] * s[l] * w[l + j * m]
					}
				}
				err = math.max(err, math.abs(a[i + j * m] - acc))
			}
		}
		assert err <= 1e-12, "'O' ${m}x${n} reconstruction ${err}"
		for i in 0 .. k {
			assert math.abs(s[i] - sref[i]) <= 1e-13 * sref[0] * f64(math.max(m, n))
		}
		// 'N' does not touch a.
		mut w2 := a.clone()
		mut dummy := []f64{len: 1}
		mut sn := []f64{len: k}
		assert dgesdd(.svd_none, m, n, mut w2, m, sn, mut dummy, 1, mut dummy, 1) == 0
		assert w2 == a
		// 'A' and 'S' leave a unchanged.
		mut w3 := a.clone()
		assert dgesdd(.svd_all, m, n, mut w3, m, sn, mut u, m, mut vt, n) == 0
		assert w3 == a
	}
}

fn test_dgesdd_argument_checks_and_nonfinite() {
	mut a := []f64{len: 6, init: f64(1)}
	mut s := []f64{len: 2}
	mut u := []f64{len: 9}
	mut vt := []f64{len: 4}
	assert dgesdd(.svd_all, -1, 2, mut a, 3, s, mut u, 3, mut vt, 2) == -2
	assert dgesdd(.svd_all, 3, -2, mut a, 3, s, mut u, 3, mut vt, 2) == -3
	assert dgesdd(.svd_all, 3, 2, mut a, 2, s, mut u, 3, mut vt, 2) == -5
	assert dgesdd(.svd_all, 3, 2, mut a, 3, s, mut u, 2, mut vt, 2) == -8
	assert dgesdd(.svd_all, 3, 2, mut a, 3, s, mut u, 3, mut vt, 1) == -10
	assert dgesdd(.svd_store, 3, 2, mut a, 3, s, mut u, 3, mut vt, 1) == -10
	assert dgesdd(.svd_none, 3, 2, mut a, 3, s, mut u, 1, mut vt, 1) == 0
	assert dgesdd(.svd_all, 0, 0, mut a, 1, s, mut u, 1, mut vt, 1) == 0
	mut bad := a.clone()
	bad[2] = math.nan()
	assert dgesdd(.svd_all, 3, 2, mut bad, 3, s, mut u, 3, mut vt, 2) == -4
	bad[2] = math.inf(1)
	assert dgesdd(.svd_none, 3, 2, mut bad, 3, s, mut u, 1, mut vt, 1) == -4
}

fn test_dgesdd_leading_dimension_padding() {
	m := 45
	n := 33
	lda := m + 5
	ldu := m + 3
	ldvt := n + 4
	k := math.min(m, n)
	base := sdd_rand(m, n, 21)
	mut a := []f64{len: lda * n, init: f64(7)}
	for j in 0 .. n {
		for i in 0 .. m {
			a[i + j * lda] = base[i + j * m]
		}
	}
	mut s := []f64{len: k}
	mut u := []f64{len: ldu * m, init: f64(7)}
	mut vt := []f64{len: ldvt * n, init: f64(7)}
	assert dgesdd(.svd_all, m, n, mut a, lda, s, mut u, ldu, mut vt, ldvt) == 0
	mut err := 0.0
	for j in 0 .. n {
		for i in 0 .. m {
			mut acc := 0.0
			for l in 0 .. k {
				acc += u[i + l * ldu] * s[l] * vt[l + j * ldvt]
			}
			err = math.max(err, math.abs(base[i + j * m] - acc))
		}
	}
	assert err <= 1e-12, 'padded reconstruction ${err}'
	// Padding rows are not touched.
	for j in 0 .. m {
		for i in m .. ldu {
			assert u[i + j * ldu] == 7.0
		}
	}
}

fn test_dormbr_blocked_matches_unblocked_and_dorgbr() {
	for sh in [[9, 5], [5, 9], [40, 40], [70, 33], [33, 70]] {
		m := sh[0]
		n := sh[1]
		k := math.min(m, n)
		mut a := sdd_rand(m, n, u64(3 * m + n))
		mut d := []f64{len: k}
		mut e := []f64{len: k - 1}
		mut tauq := []f64{len: k}
		mut taup := []f64{len: k}
		dgebrd_blocked(m, n, mut a, m, mut d, mut e, mut tauq, mut taup, 4, 1000)
		// All side/trans combinations for both Q and P.
		for vect in [ApplyOrtho.apply_q, ApplyOrtho.apply_p] {
			for left in [true, false] {
				for trans in [false, true] {
					nq := if vect == .apply_q {
						if left { m } else { m }
					} else {
						n
					}
					// C: if left, nq×5; else 6×nq.
					cm := if left { nq } else { 6 }
					cn := if left { 5 } else { nq }
					c0 := sdd_rand(cm, cn, u64(77 + cm + cn))
					mut c1 := c0.clone()
					mut c2 := c0.clone()
					tau := if vect == .apply_q { tauq } else { taup }
					kk := if vect == .apply_q { n } else { m }
					lda := m
					dormbr_blocked(vect, left, trans, cm, cn, kk, a, lda, tau, mut c1, cm,
						0, 0)
					dormbr_blocked(vect, left, trans, cm, cn, kk, a, lda, tau, mut c2, cm,
						3, 2)
					mut diff := 0.0
					for i in 0 .. c1.len {
						diff = math.max(diff, math.abs(c1[i] - c2[i]))
					}
					assert diff <= 1e-13, 'dormbr ${m}x${n} ${vect} left=${left} trans=${trans}: blocked vs unblocked ${diff}'
					// Orthogonal: preserves the Frobenius norm and
					// applying the transpose restores C.
					assert math.abs(sdd_fro(c1) - sdd_fro(c0)) <= 1e-13 * sdd_fro(c0)
					dormbr_blocked(vect, left, !trans, cm, cn, kk, a, lda, tau, mut c1,
						cm, 0, 0)
					for i in 0 .. c1.len {
						assert math.abs(c1[i] - c0[i]) <= 1e-13, 'dormbr ${m}x${n} ${vect} round trip'
					}
				}
			}
		}
	}
}
