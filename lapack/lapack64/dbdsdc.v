module lapack64

import math

// smlsiz is the maximum size of the subproblems at the bottom of the divide
// and conquer tree of dbdsdc (ILAENV(9) in the reference implementation).
pub const smlsiz = 25

// BdsdcMode selects what dbdsdc computes.
pub enum BdsdcMode as u8 {
	// Compute the singular values only.
	values_only = u8(`N`)
	// Compute the singular values and the left and right singular vectors.
	vectors = u8(`I`)
}

// dbdsdc computes the singular value decomposition (SVD) of a real n×n
// (upper or lower) bidiagonal matrix B = U*S*Vᵀ using the divide and conquer
// method, where S is a diagonal matrix with non-negative diagonal elements
// (the singular values of B), and U and V are orthogonal matrices of left and
// right singular vectors. All matrices are column-major.
//
// uplo selects upper or lower bidiagonal B; d (length n) holds the diagonal
// and e (length n-1) the off-diagonal elements. For mode = vectors the
// matrices U (n×n, ldu >= n) and Vᵀ (n×n, ldvt >= n) are computed and
// overwrite u and vt. On exit d contains the singular values in decreasing
// order and e is destroyed.
//
// The singular values are computed to high relative accuracy by the divide
// and conquer iteration in the sense that errors are bounded by eps times
// the largest singular value; use dbdsqr or dlasq1 for high relative
// accuracy of the small values.
//
// Subproblems of at most smlsiz = 25 rows are solved with dbdsqr (the QR
// iteration). If the divide and conquer iteration fails to converge (which
// only happens for pathological secular equations), the whole problem is
// recomputed with dbdsqr, so info > 0 is only returned if that fails too and
// then has the semantics of dbdsqr (the number of off-diagonal elements that
// did not converge to zero).
//
// info is 0 on success and -i if the i-th argument had an illegal value
// (1 uplo, 2 mode, 3 n, 5 d, 6 e... counting as in the argument list of
// LAPACK DBDSDC without compq 'P').
//
// This is a port of the reference LAPACK routine DBDSDC (COMPQ = 'N' and
// 'I').
pub fn dbdsdc(uplo MatrixType, mode BdsdcMode, n int, mut d []f64, mut e []f64, mut u []f64, ldu int, mut vt []f64, ldvt int) int {
	return dbdsdc_sml(uplo, mode, n, mut d, mut e, mut u, ldu, mut vt, ldvt, smlsiz)
}

// dbdsdc_sml is dbdsdc with an explicit size sml (>= 3) below which the
// subproblems are solved with the QR iteration. It is an internal routine
// exported for testing purposes (small values exercise the divide and
// conquer recursion on small matrices).
pub fn dbdsdc_sml(uplo MatrixType, mode BdsdcMode, n int, mut d []f64, mut e []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, sml int) int {
	if uplo != .upper_tri && uplo != .lower_tri {
		return -1
	}
	if n < 0 {
		return -3
	}
	vec := mode == .vectors
	if vec && (ldu < 1 || ldu < n) {
		return -7
	}
	if vec && (ldvt < 1 || ldvt < n) {
		return -9
	}
	if n == 0 {
		return 0
	}
	if d.len < n || (n > 1 && e.len < n - 1) {
		return -4
	}
	if vec && (u.len < (n - 1) * ldu + n || vt.len < (n - 1) * ldvt + n) {
		return -6
	}
	mut dummy := []f64{len: 1}
	if !vec {
		return dbdsqr(uplo, n, 0, 0, 0, mut d, mut e, mut dummy, 1, mut dummy, 1, mut
			dummy, 1)
	}
	if n == 1 {
		u[0] = math.copysign(1.0, d[0])
		vt[0] = 1.0
		d[0] = math.abs(d[0])
		return 0
	}
	nm1 := n - 1

	// If matrix lower bidiagonal, rotate it to upper bidiagonal form with
	// Givens rotations on the left; the rotations are applied to U at the end.
	mut rcs := []f64{len: nm1}
	mut rsn := []f64{len: nm1}
	if uplo == .lower_tri {
		for i in 0 .. nm1 {
			cs, sn, r := dlartg(d[i], e[i])
			d[i] = r
			e[i] = sn * d[i + 1]
			d[i + 1] = cs * d[i + 1]
			rcs[i] = cs
			rsn[i] = -sn
		}
	}

	// Scale the matrix so that its largest entry is one; this also protects
	// the QR iteration against overflow for huge entries.
	mut orgnrm := 0.0
	for i in 0 .. n {
		orgnrm = math.max(orgnrm, math.abs(d[i]))
	}
	for i in 0 .. nm1 {
		orgnrm = math.max(orgnrm, math.abs(e[i]))
	}
	dlaset_cm(n, n, u, ldu)
	dlaset_cm(n, n, vt, ldvt)
	if orgnrm == 0.0 {
		if uplo == .lower_tri {
			rot_rows(false, n, n, mut u, 0, ldu, rcs, rsn)
		}
		return 0
	}
	for i in 0 .. n {
		d[i] /= orgnrm
	}
	for i in 0 .. nm1 {
		e[i] /= orgnrm
	}
	// Keep the scaled matrix for the fallback.
	d0 := d.clone()
	e0 := e.clone()
	mut info := 0
	if n > sml {
		// Divide and conquer.
		info = dlasd0(n, 0, mut d, mut e, mut u, ldu, mut vt, ldvt, sml)
		if info != 0 {
			for i in 0 .. n {
				d[i] = d0[i]
			}
			for i in 0 .. nm1 {
				e[i] = e0[i]
			}
			dlaset_cm(n, n, u, ldu)
			dlaset_cm(n, n, vt, ldvt)
		}
	}
	if n <= sml || info != 0 {
		// Small problem (or failed update): use the QR iteration.
		info = dbdsqr(.upper_tri, n, n, n, 0, mut d, mut e, mut vt, ldvt, mut u, ldu, mut
			dummy, 1)
	}
	if info == 0 {
		for i in 0 .. n {
			d[i] *= orgnrm
		}
	}
	if info != 0 {
		return info
	}

	// Use selection sort to minimize swaps of singular vectors.
	for ii in 1 .. n {
		i := ii - 1
		mut kk := i
		mut p := d[i]
		for j in ii .. n {
			if d[j] > p {
				kk = j
				p = d[j]
			}
		}
		if kk != i {
			d[kk] = d[i]
			d[i] = p
			for r in 0 .. n {
				u[r + i * ldu], u[r + kk * ldu] = u[r + kk * ldu], u[r + i * ldu]
			}
			for c in 0 .. n {
				vt[i + c * ldvt], vt[kk + c * ldvt] = vt[kk + c * ldvt], vt[i + c * ldvt]
			}
		}
	}

	// If B was lower bidiagonal, update U by those Givens rotations which
	// rotated B to be upper bidiagonal.
	if uplo == .lower_tri {
		rot_rows(false, n, n, mut u, 0, ldu, rcs, rsn)
	}
	return 0
}

// dlaset_cm sets the n×n column-major block of a to the identity matrix.
fn dlaset_cm(m int, n int, a []f64, lda int) {
	mut am := unsafe { a }
	for j in 0 .. n {
		for i in 0 .. m {
			am[i + j * lda] = if i == j { 1.0 } else { 0.0 }
		}
	}
}
