module lapack64

import math

// dhseqr computes the eigenvalues of a real upper Hessenberg n×n column-major
// matrix H and, optionally, the matrices T and Z from the Schur decomposition
// H = Z*T*Zᵀ, where T is an upper quasi-triangular matrix (the Schur form)
// and Z is the orthogonal matrix of Schur vectors.
//
// job selects whether only the eigenvalues (eigenvalues_only) or also the
// Schur form T (eigenvalues_and_schur) are computed. compz selects the Schur
// vectors: schur_none computes none, schur_orig (Z must contain the
// orthogonal matrix Q from the reduction to Hessenberg form on entry) returns
// Q*Z, and schur_hess initializes Z to the identity and returns the Schur
// vectors of H.
//
// ilo and ihi are 1-based. It is assumed that H is already upper triangular
// in rows and columns 1:ilo-1 and ihi+1:n (as set up by dgebal); ilo = 1 and
// ihi = n are always valid. wr and wi (length >= n) receive the real and
// imaginary parts of the eigenvalues; complex conjugate pairs appear
// consecutively with the positive imaginary part first. When T is requested
// its 2×2 diagonal blocks are in standardized form (equal diagonal entries and
// off-diagonal entries of opposite sign).
//
// It returns 0 on success, -i if the i-th argument had an illegal value, and
// i > 0 if the QR algorithm failed to compute all the eigenvalues; in that
// case the elements wr[i:n] hold the eigenvalues that converged and H is not
// in Schur form.
//
// Only the double-shift QR algorithm (dlahqr) is used, which is robust and
// efficient for the matrix orders where a pure-V implementation is practical;
// the multishift aggressive early deflation of LAPACK DLAQR0 is not
// implemented.
pub fn dhseqr(job SchurJob, compz SchurComp, n int, ilo int, ihi int, mut h []f64, ldh int, mut wr []f64, mut wi []f64, mut z []f64, ldz int) int {
	wantt := job == .eigenvalues_and_schur
	initz := compz == .schur_hess
	wantz := initz || compz == .schur_orig
	if job != .eigenvalues_only && job != .eigenvalues_and_schur {
		return -1
	}
	if compz != .schur_none && !wantz {
		return -2
	}
	if n < 0 {
		return -3
	}
	if ilo < 1 || ilo > math.max(1, n) {
		return -4
	}
	if ihi < math.min(ilo, n) || ihi > n {
		return -5
	}
	if ldh < math.max(1, n) {
		return -7
	}
	if ldz < 1 || (wantz && ldz < math.max(1, n)) {
		return -11
	}
	if n == 0 {
		return 0
	}
	// Copy eigenvalues isolated by dgebal.
	for i in 0 .. ilo - 1 {
		wr[i] = h[i + i * ldh]
		wi[i] = 0
	}
	for i in ihi .. n {
		wr[i] = h[i + i * ldh]
		wi[i] = 0
	}
	// Initialize Z, if requested.
	if initz {
		for j in 0 .. n {
			for i in 0 .. n {
				z[i + j * ldz] = 0
			}
			z[j + j * ldz] = 1
		}
	}
	// Quick return if possible.
	if ilo == ihi {
		wr[ilo - 1] = h[ilo - 1 + (ilo - 1) * ldh]
		wi[ilo - 1] = 0
		return 0
	}
	info := dlahqr(wantt, wantz, n, ilo - 1, ihi - 1, mut h, ldh, mut wr, mut wi, 0, n - 1, mut
		z, math.max(ldz, 1))
	// Clear out the trash, if necessary.
	if (wantt || info != 0) && n > 2 {
		for j in 0 .. n - 2 {
			for i in j + 2 .. n {
				h[i + j * ldh] = 0
			}
		}
	}
	return info
}
