module lapack64

import math

// dgelq2 computes an LQ factorization of the m×n matrix A.
//
// In an LQ factorization, L is an m×m lower triangular matrix and Q is an n×n
// orthonormal matrix, with A = L·Q.
//
// A is stored row-major with leading dimension lda (lda >= max(1,n)), matching
// dgeqr2. A is modified to contain the information to construct L and Q. The
// lower triangle of A contains the matrix L. The upper triangular elements (not
// including the diagonal) contain the elementary reflectors. tau is modified
// to contain the reflector scales. tau must have length min(m,n), and this
// function will panic otherwise.
//
// The ith elementary reflector can be explicitly constructed by first
// extracting the
//
//	v[j] = 0           j < i
//	v[j] = 1           j == i
//	v[j] = a[i*lda+j]  j > i
//
// and computing H_i = I - tau[i] · v · vᵀ.
//
// The orthonormal matrix Q can be constructed from a product of these
// elementary reflectors, Q = H_0 · H_1 · ... · H_{k-1}, where k = min(m,n).
//
// work is temporary storage of length at least m and this function will panic
// otherwise. It holds the intermediate row projections.
//
// dgelq2 is an internal routine. It is exported for testing purposes.
pub fn dgelq2(m int, n int, mut a []f64, lda int, mut tau []f64, mut work []f64) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if lda < math.max(1, n) {
		panic(bad_ld_a)
	}
	if work.len < m {
		panic(short_work)
	}

	k := math.min(m, n)
	if k == 0 {
		return
	}
	if a.len < (m - 1) * lda + n {
		panic(short_a)
	}
	if tau.len != k {
		panic(bad_len_tau)
	}

	for i := 0; i < k; i++ {
		// Generate elementary reflector H_i for row i.
		aii := a[i * lda + i]
		mut x_slice := unsafe { a[i * lda + i + 1..] }
		beta, tau_value := dlarfg(n - i, aii, mut x_slice, 1)
		a[i * lda + i] = beta
		tau[i] = tau_value
		if i < m - 1 {
			// Apply H_i = I - tau·v·vᵀ on the right of the trailing rows.
			// v[0] = 1 is stored implicitly.
			a[i * lda + i] = 1.0
			for row := i + 1; row < m; row++ {
				mut projection := 0.0
				for column := i; column < n; column++ {
					projection += a[row * lda + column] * a[i * lda + column]
				}
				work[row - i - 1] = projection
			}
			for row := i + 1; row < m; row++ {
				scale := tau[i] * work[row - i - 1]
				for column := i; column < n; column++ {
					a[row * lda + column] -= scale * a[i * lda + column]
				}
			}
			a[i * lda + i] = beta
		}
	}
}
