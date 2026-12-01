module lapack64

import math

// dgesdd computes the singular value decomposition (SVD) of a real m×n
// column-major matrix A, optionally computing the left and/or right singular
// vectors, using a divide and conquer method for the bidiagonal SVD:
//
//	A = U * Σ * Vᵀ
//
// where Σ is an m×n matrix that is zero except for its min(m,n) diagonal
// elements (the singular values, returned in s in descending order), U is an
// m×m orthogonal matrix and V is an n×n orthogonal matrix. Note that the
// routine returns Vᵀ, not V.
//
// jobz specifies the columns of U and rows of Vᵀ that are computed:
//   - svd_all: all m columns of U and all n rows of Vᵀ are returned in u
//     (ldu >= m) and vt (ldvt >= n);
//   - svd_store: the first min(m,n) columns of U and rows of Vᵀ are returned
//     in u (ldu >= m) and vt (ldvt >= min(m,n));
//   - svd_overwrite: if m >= n the first n columns of U overwrite a and all n
//     rows of Vᵀ are returned in vt (ldvt >= n); otherwise all m columns of U
//     are returned in u (ldu >= m) and the first m rows of Vᵀ overwrite a;
//   - svd_none: no singular vectors are computed.
//
// On exit a is left unchanged unless it receives an overwritten factor.
//
// A is scaled when its largest entry is very small or very large. Wide
// matrices are handled through the transpose. For m much larger than n
// (m >= 11n/6) the matrix is first reduced by a QR factorization; the
// resulting square matrix (or A itself) is bidiagonalized with dgebrd, the
// bidiagonal SVD is computed with dbdsdc, and the singular vectors are
// obtained by applying the dgebrd reflectors with dormbr.
//
// The return value is info: 0 on success; -i if the i-th argument had an
// illegal value; -4 is also returned if A contains NaN or Inf; and i > 0 if
// the bidiagonal SVD did not converge (see dbdsdc).
//
// Compared with the LAPACK routine the work and iwork arguments are omitted
// (workspace is allocated internally).
pub fn dgesdd(jobz SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int) int {
	return dgesdd_blocked(jobz, m, n, mut a, lda, s, mut u, ldu, mut vt, ldvt, 0, 0)
}

// dgesdd_blocked is dgesdd with an explicit block size nb and crossover nx for
// the blocked bidiagonalization (nb <= 0 or nx <= 0 select the defaults). It
// is an internal routine exported for testing purposes.
pub fn dgesdd_blocked(jobz SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, nb int, nx int) int {
	minmn := math.min(m, n)
	wntqa := jobz == .svd_all
	wntqs := jobz == .svd_store
	wntqo := jobz == .svd_overwrite
	wntqn := jobz == .svd_none
	wntqas := wntqa || wntqs
	if !(wntqa || wntqs || wntqo || wntqn) {
		return -1
	}
	if m < 0 {
		return -2
	}
	if n < 0 {
		return -3
	}
	if lda < math.max(1, m) {
		return -5
	}
	if ldu < 1 || (wntqas && ldu < m) || (wntqo && m < n && ldu < m) {
		return -8
	}
	if ldvt < 1 || (wntqa && ldvt < n) || (wntqs && ldvt < minmn) || (wntqo && m >= n
		&& ldvt < n) {
		return -10
	}
	if m == 0 || n == 0 {
		return 0
	}
	if a.len < (n - 1) * lda + m {
		return -4
	}
	if s.len < minmn {
		return -6
	}
	// Map jobz onto the jobs of the shared driver.
	jobu, jobvt := if wntqa {
		SVDJob.svd_all, SVDJob.svd_all
	} else if wntqs {
		SVDJob.svd_store, SVDJob.svd_store
	} else if wntqo {
		if m >= n {
			SVDJob.svd_overwrite, SVDJob.svd_store
		} else {
			SVDJob.svd_store, SVDJob.svd_overwrite
		}
	} else {
		SVDJob.svd_none, SVDJob.svd_none
	}
	cu := if jobu == .svd_all {
		m
	} else if jobu == .svd_none {
		0
	} else {
		minmn
	}
	rv := if jobvt == .svd_all {
		n
	} else if jobvt == .svd_none {
		0
	} else {
		minmn
	}
	if jobu != .svd_none && jobu != .svd_overwrite && u.len < (cu - 1) * ldu + m {
		return -7
	}
	if jobvt != .svd_none && jobvt != .svd_overwrite && vt.len < (n - 1) * ldvt + rv {
		return -9
	}
	return svd_core(true, jobu, jobvt, m, n, mut a, lda, s, mut u, ldu, mut vt, ldvt, nb, nx)
}

// svd_tall_dc is the divide and conquer counterpart of svd_tall_qr: it
// computes the SVD of the m×n (m >= n) column-major matrix w (leading
// dimension m, destroyed). The singular values are returned in sv (length n).
// If cu > 0 (and wantvt) the first cu columns (n or m) of U are stored in ub
// (m×cu, zero initialised, leading dimension m) and Vᵀ (n×n, leading
// dimension n) in vb. The vectors are requested together.
fn svd_tall_dc(m int, n int, mut w []f64, mut sv []f64, cu int, mut ub []f64, wantvt bool, mut vb []f64, nb_ int, nx_ int) int {
	nbs := if nb_ > 0 { nb_ } else { default_nb }
	nx_brd := if nx_ > 0 { nx_ } else { default_nx_brd }
	mut d := []f64{len: n}
	mut e := []f64{len: if n > 1 { n - 1 } else { 0 }}
	mut tauq := []f64{len: n}
	mut taup := []f64{len: n}
	mut dummy := []f64{len: 1}
	mnthr := (n * 11) / 6
	use_qr := m > n && m >= mnthr
	vectors := cu > 0 && wantvt
	mut info := 0

	if !vectors {
		if use_qr {
			mut tauqr := []f64{len: n}
			qr_cm(m, n, mut w, mut tauqr)
			mut r := []f64{len: n * n}
			for j in 0 .. n {
				for i in 0 .. j + 1 {
					r[i + j * n] = w[i + j * m]
				}
			}
			dgebrd_blocked(n, n, mut r, n, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		} else {
			dgebrd_blocked(m, n, mut w, m, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		}
		info = dbdsdc(.upper_tri, .values_only, n, mut d, mut e, mut dummy, 1, mut dummy,
			1)
		for i in 0 .. n {
			sv[i] = d[i]
		}
		return info
	}

	if use_qr {
		// A = Q*R, R = Qb*B*Pᵀ, B = U1*S*VTb.
		mut tauqr := []f64{len: n}
		qr_cm(m, n, mut w, mut tauqr)
		mut r := []f64{len: n * n}
		for j in 0 .. n {
			for i in 0 .. j + 1 {
				r[i + j * n] = w[i + j * m]
			}
		}
		dgebrd_blocked(n, n, mut r, n, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		mut u1 := []f64{len: n * n}
		info = dbdsdc(.upper_tri, .vectors, n, mut d, mut e, mut u1, n, mut vb, n)
		if info != 0 {
			return info
		}
		dormbr(.apply_q, true, false, n, n, n, r, n, tauq, mut u1, n)
		dormbr(.apply_p, false, true, n, n, n, r, n, taup, mut vb, n)
		// U = Q * [U1 0; 0 I].
		for j in 0 .. n {
			for i in 0 .. n {
				ub[i + j * m] = u1[i + j * n]
			}
		}
		for j in n .. cu {
			ub[j + j * m] = 1.0
		}
		dormbr(.apply_q, true, false, m, cu, n, w, m, tauqr, mut ub, m)
	} else {
		dgebrd_blocked(m, n, mut w, m, mut d, mut e, mut tauq, mut taup, nbs, nx_brd)
		info = dbdsdc(.upper_tri, .vectors, n, mut d, mut e, mut ub, m, mut vb, n)
		if info != 0 {
			return info
		}
		for j in n .. cu {
			ub[j + j * m] = 1.0
		}
		dormbr(.apply_q, true, false, m, cu, n, w, m, tauq, mut ub, m)
		dormbr(.apply_p, false, true, n, n, n, w, m, taup, mut vb, n)
	}
	for i in 0 .. n {
		sv[i] = d[i]
	}
	return 0
}
