module lapack64

import math

// orgqr_cm generates the m×n matrix Q with orthonormal columns defined as the
// first n columns of a product of k elementary reflectors H_0*H_1*...*H_{k-1}
// of order m, as returned by dgeqrf (column-major, unblocked). The block of a
// starts at offset ao.
fn orgqr_cm(m int, n int, k int, mut a []f64, ao int, lda int, tau []f64) {
	if n <= 0 {
		return
	}
	// Columns k..n-1 are initialised to columns of the unit matrix.
	for j in k .. n {
		for l in 0 .. m {
			a[ao + l + j * lda] = 0.0
		}
		a[ao + j + j * lda] = 1.0
	}
	for i := k - 1; i >= 0; i-- {
		// Apply H_i to A[i:m, i+1:n] from the left.
		if i < n - 1 {
			a[ao + i + i * lda] = 1.0
			v := unit_vec(m - i, a, ao + i + i * lda, 1)
			reflect_left(m - i, n - i - 1, v, tau[i], mut a, ao + i + (i + 1) * lda, lda)
		}
		for l in i + 1 .. m {
			a[ao + l + i * lda] *= -tau[i]
		}
		a[ao + i + i * lda] = 1.0 - tau[i]
		// Set A[0:i, i] to zero.
		for l in 0 .. i {
			a[ao + l + i * lda] = 0.0
		}
	}
}

// orglq_cm generates the m×n matrix Q with orthonormal rows defined as the
// first m rows of a product of k elementary reflectors
// H_{k-1}*...*H_1*H_0 of order n, as returned by dgelqf (column-major,
// unblocked). The block of a starts at offset ao.
fn orglq_cm(m int, n int, k int, mut a []f64, ao int, lda int, tau []f64) {
	if m <= 0 {
		return
	}
	if k < m {
		// Rows k..m-1 are initialised to rows of the unit matrix.
		for j in 0 .. n {
			for l in k .. m {
				a[ao + l + j * lda] = 0.0
			}
			if j >= k && j < m {
				a[ao + j + j * lda] = 1.0
			}
		}
	}
	for i := k - 1; i >= 0; i-- {
		// Apply H_i to A[i:m, i:n] from the right.
		if i < n - 1 {
			if i < m - 1 {
				a[ao + i + i * lda] = 1.0
				v := unit_vec(n - i, a, ao + i + i * lda, lda)
				reflect_right(m - i - 1, n - i, v, tau[i], mut a, ao + i + 1 + i * lda,
					lda)
			}
			for l in i + 1 .. n {
				a[ao + i + l * lda] *= -tau[i]
			}
		}
		a[ao + i + i * lda] = 1.0 - tau[i]
		// Set A[i, 0:i] to zero.
		for l in 0 .. i {
			a[ao + i + l * lda] = 0.0
		}
	}
}

// dorgbr generates the orthogonal matrix Q or Pᵀ determined by dgebrd when
// reducing a real matrix A to bidiagonal form A = Q*B*Pᵀ. The matrix a is
// column-major with leading dimension lda.
//
// If vect is generate_q, a holds the reflectors returned by dgebrd for an
// m×k matrix and dorgbr returns the first n columns of Q (m×n). If m >= k,
// Q is the product H_0...H_{k-1} and n >= k is not required to be m; if
// m < k, Q is of order m and n must equal m.
//
// If vect is generate_pt, a holds the reflectors returned by dgebrd for a
// k×n matrix and dorgbr returns the first m rows of Pᵀ (m×n). If k < n, Pᵀ
// is the product of k reflectors and m <= n; if k >= n, Pᵀ is of order n and
// m must equal n.
//
// tau holds the reflector scalars (tauq or taup from dgebrd).
pub fn dorgbr(vect GenOrtho, m int, n int, k int, mut a []f64, lda int, tau []f64) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if k < 0 {
		panic(k_lt0)
	}
	match vect {
		.generate_q {
			if m < k {
				if n != m {
					panic(n_gtm)
				}
			} else if n > m || n < math.min(m, k) {
				panic(n_gtm)
			}
		}
		.generate_pt {
			if k >= n {
				if m != n {
					panic(n_gtm)
				}
			} else if m > n || m < math.min(n, k) {
				panic(n_gtm)
			}
		}
	}
	if lda < math.max(1, m) {
		panic(bad_ld_a)
	}
	if m == 0 || n == 0 {
		return
	}
	if a.len < (n - 1) * lda + m {
		panic(short_a)
	}
	match vect {
		.generate_q {
			if m >= k {
				orgqr_cm(m, n, k, mut a, 0, lda, tau)
				return
			}
			// m < k: shift the reflector vectors one column to the right and
			// set the first row and column of Q to those of the unit matrix.
			for j := m - 1; j >= 1; j-- {
				a[j * lda] = 0.0
				for i in j + 1 .. m {
					a[i + j * lda] = a[i + (j - 1) * lda]
				}
			}
			a[0] = 1.0
			for i in 1 .. m {
				a[i] = 0.0
			}
			if m > 1 {
				orgqr_cm(m - 1, m - 1, m - 1, mut a, 1 + lda, lda, tau)
			}
		}
		.generate_pt {
			if k < n {
				orglq_cm(m, n, k, mut a, 0, lda, tau)
				return
			}
			// k >= n: shift the reflector vectors one row downward and set the
			// first row and column of Pᵀ to those of the unit matrix.
			a[0] = 1.0
			for i in 1 .. n {
				a[i] = 0.0
			}
			for j in 1 .. n {
				for i := j - 1; i >= 1; i-- {
					a[i + j * lda] = a[i - 1 + j * lda]
				}
				a[j * lda] = 0.0
			}
			if n > 1 {
				orglq_cm(n - 1, n - 1, n - 1, mut a, 1 + lda, lda, tau)
			}
		}
	}
}
