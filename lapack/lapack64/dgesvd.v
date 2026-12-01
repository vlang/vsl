module lapack64

import math

// dgesvd computes the singular value decomposition (SVD) of a real m×n
// column-major matrix A, optionally computing the left and/or right singular
// vectors:
//
//	A = U * Σ * Vᵀ
//
// where Σ is an m×n matrix that is zero except for its min(m,n) diagonal
// elements (the singular values, returned in s in descending order), U is an
// m×m orthogonal matrix and V is an n×n orthogonal matrix. Note that the
// routine returns Vᵀ, not V.
//
// jobu specifies the columns of U that are computed:
//   - svd_all: all m columns of U are returned in u (ldu >= m);
//   - svd_store: the first min(m,n) columns of U are returned in u (ldu >= m);
//   - svd_overwrite: the first min(m,n) columns of U overwrite a;
//   - svd_none: no columns of U are computed.
//
// jobvt is analogous for Vᵀ: svd_all returns all n rows in vt (ldvt >= n),
// svd_store returns the first min(m,n) rows in vt (ldvt >= min(m,n)),
// svd_overwrite overwrites a with the first min(m,n) rows of Vᵀ and svd_none
// computes none. jobu and jobvt must not both be svd_overwrite.
//
// On exit a is left unchanged unless it receives an overwritten factor.
// superb is accepted for LAPACKE compatibility and is not referenced.
//
// A is first scaled when its largest entry is very small or very large. For
// m much larger than n the matrix is first reduced by a QR factorization
// (and for n much larger than m the transpose is used, which is the LQ
// preconditioning of the reference implementation), then bidiagonalized with
// dgebrd and diagonalized with dbdsqr.
//
// The return value is info: 0 on success; -i if the i-th argument had an
// illegal value; -4 is also returned if A contains NaN or Inf; and i > 0 if
// dbdsqr did not converge, in which case i is the number of off-diagonal
// elements of the intermediate bidiagonal form that did not converge to zero.
pub fn dgesvd(jobu SVDJob, jobvt SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, superb []f64) int {
	return dgesvd_blocked(jobu, jobvt, m, n, mut a, lda, s, mut u, ldu, mut vt, ldvt,
		superb, 0, 0)
}

// dgesvd_blocked is dgesvd with an explicit block size nb and crossover nx for
// the blocked bidiagonalization and orthogonal factor generation (nb <= 0 or
// nx <= 0 select the defaults of each routine). It is an
// internal routine exported for testing purposes.
pub fn dgesvd_blocked(jobu SVDJob, jobvt SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, superb []f64, nb int, nx int) int {
	minmn := math.min(m, n)
	wntua := jobu == .svd_all
	wntus := jobu == .svd_store
	wntuo := jobu == .svd_overwrite
	wntuas := wntua || wntus
	wntva := jobvt == .svd_all
	wntvs := jobvt == .svd_store
	wntvo := jobvt == .svd_overwrite
	wntvas := wntva || wntvs

	mut info := 0
	if !(wntua || wntus || wntuo || jobu == .svd_none) {
		info = -1
	} else if !(wntva || wntvs || wntvo || jobvt == .svd_none) || (wntvo && wntuo) {
		info = -2
	} else if m < 0 {
		info = -3
	} else if n < 0 {
		info = -4
	} else if lda < math.max(1, m) {
		info = -6
	} else if ldu < 1 || (wntuas && ldu < m) {
		info = -9
	} else if ldvt < 1 || (wntva && ldvt < n) || (wntvs && ldvt < minmn) {
		info = -11
	}
	if info != 0 {
		return info
	}

	// Quick return if possible.
	if m == 0 || n == 0 {
		return 0
	}

	// Number of columns of U and rows of Vᵀ to be generated.
	cu := if wntua {
		m
	} else if wntus || wntuo {
		minmn
	} else {
		0
	}
	rv := if wntva {
		n
	} else if wntvs || wntvo {
		minmn
	} else {
		0
	}

	if a.len < (n - 1) * lda + m {
		return -5
	}
	if s.len < minmn {
		return -7
	}
	if wntuas && u.len < (cu - 1) * ldu + m {
		return -8
	}
	if wntvas && vt.len < (n - 1) * ldvt + rv {
		return -10
	}

	return svd_core(false, jobu, jobvt, m, n, mut a, lda, s, mut u, ldu, mut vt, ldvt, nb, nx)
}

// svd_core is the common driver of dgesvd and dgesdd for validated
// arguments: it copies and scales A, reduces wide matrices by transposition,
// runs the tall-matrix SVD (QR iteration when dc is false, divide and conquer
// when true) and copies the factors out. See dgesvd for the argument
// semantics.
fn svd_core(dc bool, jobu SVDJob, jobvt SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, nb int, nx int) int {
	minmn := math.min(m, n)
	wntua := jobu == .svd_all
	wntus := jobu == .svd_store
	wntuo := jobu == .svd_overwrite
	wntva := jobvt == .svd_all
	wntvs := jobvt == .svd_store
	wntvo := jobvt == .svd_overwrite
	mut info := 0
	cu := if wntua {
		m
	} else if wntus || wntuo {
		minmn
	} else {
		0
	}
	rv := if wntva {
		n
	} else if wntvs || wntvo {
		minmn
	} else {
		0
	}

	// Copy A into a contiguous working matrix (column-major, leading
	// dimension m) and check for non-finite entries.
	mut w := []f64{len: m * n}
	mut anrm := 0.0
	for j in 0 .. n {
		for i in 0 .. m {
			v := a[i + j * lda]
			if math.is_nan(v) || math.is_inf(v, 0) {
				return -4
			}
			w[i + j * m] = v
			anrm = math.max(anrm, math.abs(v))
		}
	}

	// Scale A if the max element is outside the range [smlnum, bignum].
	smlnum := math.sqrt(dlamch_s) / dlamch_e
	bignum := 1.0 / smlnum
	mut scale := 1.0
	if anrm > 0 && anrm < smlnum {
		scale = smlnum / anrm
	} else if anrm > bignum {
		scale = bignum / anrm
	}
	if scale != 1.0 {
		for i in 0 .. w.len {
			w[i] *= scale
		}
	}

	mut sv := []f64{len: minmn}
	mut ub := []f64{}
	mut vb := []f64{}
	if m >= n {
		// ub is m×cu, vb is n×n (rv is n or 0).
		ub = []f64{len: m * cu}
		vb = []f64{len: rv * n}
		info = svd_tall(dc, m, n, mut w, mut sv, cu, mut ub, rv > 0, mut vb, nb, nx)
	} else {
		// Work on Aᵀ (n×m, n > m): Aᵀ = U' Σ V'ᵀ so A = V' Σ U'ᵀ.
		mut wt := []f64{len: m * n}
		for j in 0 .. n {
			for i in 0 .. m {
				wt[j + i * n] = w[i + j * m]
			}
		}
		// U' is n×rv, V'ᵀ is m×m (when cu > 0).
		mut ut := []f64{len: n * rv}
		mut vtt := []f64{len: m * m}
		info = svd_tall(dc, n, m, mut wt, mut sv, rv, mut ut, cu > 0, mut vtt, nb, nx)
		// U = V' (m×cu).
		ub = []f64{len: m * cu}
		for j in 0 .. cu {
			for i in 0 .. m {
				ub[i + j * m] = vtt[j + i * m]
			}
		}
		// Vᵀ = U'ᵀ (rv×n).
		vb = []f64{len: rv * n}
		for j in 0 .. n {
			for i in 0 .. rv {
				vb[i + j * rv] = ut[j + i * n]
			}
		}
	}

	// Undo scaling and store the singular values.
	mut sm := unsafe { s }
	for i in 0 .. minmn {
		sm[i] = if scale != 1.0 { sv[i] / scale } else { sv[i] }
	}

	// Copy the factors out.
	if wntuo {
		for j in 0 .. cu {
			for i in 0 .. m {
				a[i + j * lda] = ub[i + j * m]
			}
		}
	} else if cu > 0 {
		for j in 0 .. cu {
			for i in 0 .. m {
				u[i + j * ldu] = ub[i + j * m]
			}
		}
	}
	if wntvo {
		for j in 0 .. n {
			for i in 0 .. rv {
				a[i + j * lda] = vb[i + j * rv]
			}
		}
	} else if rv > 0 {
		for j in 0 .. n {
			for i in 0 .. rv {
				vt[i + j * ldvt] = vb[i + j * rv]
			}
		}
	}
	return info
}

// svd_tall dispatches to the QR-iteration or divide and conquer tall-matrix
// SVD.
fn svd_tall(dc bool, m int, n int, mut w []f64, mut sv []f64, cu int, mut ub []f64, wantvt bool, mut vb []f64, nb_ int, nx_ int) int {
	if dc {
		return svd_tall_dc(m, n, mut w, mut sv, cu, mut ub, wantvt, mut vb, nb_, nx_)
	}
	return svd_tall_qr(m, n, mut w, mut sv, cu, mut ub, wantvt, mut vb, nb_, nx_)
}

// svd_tall computes the SVD of the m×n (m >= n) column-major matrix w
// (leading dimension m, destroyed). The singular values are returned in sv
// (length n). If cu > 0 the first cu columns (n or m) of U are stored in ub
// (m×cu, leading dimension m); if wantvt, Vᵀ (n×n, leading dimension n) is
// stored in vb.
fn svd_tall_qr(m int, n int, mut w []f64, mut sv []f64, cu int, mut ub []f64, wantvt bool, mut vb []f64, nb_ int, nx_ int) int {
	nbs := if nb_ > 0 { nb_ } else { default_nb }
	nx_brd := if nx_ > 0 { nx_ } else { default_nx_brd }
	nx_q := if nx_ > 0 { nx_ } else { default_nx_orgq }
	nx_l := if nx_ > 0 { nx_ } else { default_nx_orgl }
	mut d := []f64{len: n}
	mut e := []f64{len: if n > 1 { n - 1 } else { 0 }}
	mut tauq := []f64{len: n}
	mut taup := []f64{len: n}
	mut dummy := []f64{len: 1}
	mnthr := (n * 16) / 10
	ncvt := if wantvt { n } else { 0 }
	mut info := 0
	if m > n && m >= mnthr {
		// Path with QR preconditioning: A = Q*R, R = Qb*B*Pᵀ.
		mut tauqr := []f64{len: n}
		qr_cm(m, n, mut w, mut tauqr)
		mut r := []f64{len: n * n}
		for j in 0 .. n {
			for i in 0 .. j + 1 {
				r[i + j * n] = w[i + j * m]
			}
		}
		dgebrd_blocked(n, n, mut r, n, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		nru := if cu > 0 { n } else { 0 }
		mut u1 := []f64{len: n * nru}
		if cu > 0 {
			for j in 0 .. n {
				for i in j + 1 .. n {
					u1[i + j * n] = r[i + j * n]
				}
			}
			dorgbr_blocked(.generate_q, n, n, n, mut u1, n, tauq, nbs, nx_q)
		}
		if wantvt {
			for j in 0 .. n {
				for i in 0 .. j + 1 {
					vb[i + j * n] = r[i + j * n]
				}
			}
			dorgbr_blocked(.generate_pt, n, n, n, mut vb, n, taup, nbs, nx_l)
		}
		info = dbdsqr(.upper_tri, n, ncvt, nru, 0, mut d, mut e, mut vb, n, mut u1, n, mut
			dummy, 1)
		if cu > 0 {
			// U = Q * [U1 0; 0 I].
			for j in 0 .. n {
				for i in 0 .. n {
					ub[i + j * m] = u1[i + j * n]
				}
			}
			for j in n .. cu {
				ub[j + j * m] = 1.0
			}
			for i := n - 1; i >= 0; i-- {
				if tauqr[i] == 0 {
					continue
				}
				v := unit_vec(m - i, w, i + i * m, 1)
				reflect_left(m - i, cu, v, tauqr[i], mut ub, i, m)
			}
		}
	} else {
		dgebrd_blocked(m, n, mut w, m, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		nru := if cu > 0 { m } else { 0 }
		if cu > 0 {
			for j in 0 .. n {
				for i in j + 1 .. m {
					ub[i + j * m] = w[i + j * m]
				}
			}
			dorgbr_blocked(.generate_q, m, cu, n, mut ub, m, tauq, nbs, nx_q)
		}
		if wantvt {
			for j in 0 .. n {
				for i in 0 .. j + 1 {
					vb[i + j * n] = w[i + j * m]
				}
			}
			dorgbr_blocked(.generate_pt, n, n, n, mut vb, n, taup, nbs, nx_l)
		}
		info = dbdsqr(.upper_tri, n, ncvt, nru, 0, mut d, mut e, mut vb, n, mut ub, m, mut
			dummy, 1)
	}
	for i in 0 .. n {
		sv[i] = d[i]
	}
	return info
}

// qr_cm computes the unblocked Householder QR factorization of the m×n
// column-major matrix a (leading dimension m, m >= n). On exit the upper
// triangle holds R and the reflectors are stored below the diagonal.
fn qr_cm(m int, n int, mut a []f64, mut tau []f64) {
	for i in 0 .. n {
		mut x := unsafe { a[math.min(i + 1, m - 1) + i * m..] }
		beta, t := dlarfg(m - i, a[i + i * m], mut x, 1)
		tau[i] = t
		a[i + i * m] = beta
		if i < n - 1 && t != 0 {
			a[i + i * m] = 1.0
			v := unit_vec(m - i, a, i + i * m, 1)
			reflect_left(m - i, n - i - 1, v, t, mut a, i + (i + 1) * m, m)
			a[i + i * m] = beta
		}
	}
}
