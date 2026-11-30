module lapack64

import math

// dgesvd computes the singular value decomposition (SingularValueDecomposition) of a real matrix A.
//
// NOT IMPLEMENTED in the pure-V backend: after argument validation it returns
// `info_not_implemented` and leaves s, u and vt untouched. Build with
// `-d vsl_lapack_lapacke` to use LAPACKE.
pub fn dgesvd(jobu SVDJob, jobvt SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, superb []f64) int {
	if m == 0 || n == 0 {
		return 0
	}

	mut info := 0
	if jobu != .svd_all && jobu != .svd_store && jobu != .svd_overwrite && jobu != .svd_none {
		info = -1
	} else if jobvt != .svd_all && jobvt != .svd_store && jobvt != .svd_overwrite
		&& jobvt != .svd_none {
		info = -2
	} else if m < 0 {
		info = -3
	} else if n < 0 {
		info = -4
	} else if lda < math.max(1, m) {
		info = -6
	} else if ldu < 1 || (jobu == .svd_store && ldu < m) || (jobu == .svd_all && ldu < m) {
		info = -9
	} else if ldvt < 1 || (jobvt == .svd_store && ldvt < n) || (jobvt == .svd_all && ldvt < n) {
		info = -11
	}

	if info != 0 {
		return info
	}

	// Quick return if possible
	if m == 0 || n == 0 {
		return 0
	}

	// There is no pure-V bidiagonalization/QR iteration yet (dgebrd, dorgbr
	// and dbdsqr are missing). Report failure instead of success so callers
	// never consume the uncomputed s, u and vt.
	return info_not_implemented
}
