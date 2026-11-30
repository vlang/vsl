module lapack64

import math

// dgehrd reduces a general real matrix A to upper Hessenberg form H by an orthogonal similarity transformation.
//
// NOT IMPLEMENTED in the pure-V backend (except for the trivial ihi - ilo < 1
// case): it returns `info_not_implemented` and leaves a and tau untouched.
// Build with `-d vsl_lapack_lapacke` to use LAPACKE.
pub fn dgehrd(n int, ilo int, ihi int, mut a []f64, lda int, tau []f64) int {
	if n == 0 {
		return 0
	}

	mut info := 0
	if n < 0 {
		info = -1
	} else if ilo < 1 || ilo > math.max(1, n) {
		info = -2
	} else if ihi < math.min(ilo, n) || ihi > n {
		info = -3
	} else if lda < math.max(1, n) {
		info = -5
	}

	if info != 0 {
		return info
	}

	// Quick return if possible
	if n == 0 {
		return 0
	}

	// A matrix with at most one active row is already in Hessenberg form.
	if ihi - ilo < 1 {
		return 0
	}
	// The Householder reduction is not implemented in the pure-V backend.
	// Report failure instead of success so callers never consume an
	// unreduced matrix and uninitialised tau.
	return info_not_implemented
}
