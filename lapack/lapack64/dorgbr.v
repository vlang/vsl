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

// larft_cm forms the k×k upper triangular factor T (column-major, leading
// dimension k) of the block reflector H = H_0*...*H_{k-1} = I - V*T*Vᵀ from
// the explicit r×k matrix v (unit lower trapezoidal, leading dimension r)
// and the scalars tau.
fn larft_cm(r int, k int, v []f64, tau []f64, mut t []f64) {
	mut w := []f64{len: k}
	for i in 0 .. k {
		for j in 0 .. k {
			t[j + i * k] = 0.0
		}
		ti := tau[i]
		if ti == 0.0 {
			continue
		}
		t[i + i * k] = ti
		if i == 0 {
			continue
		}
		for j in 0 .. i {
			mut s := 0.0
			for l in i .. r {
				s += v[l + j * r] * v[l + i * r]
			}
			w[j] = -ti * s
		}
		// T(0:i, i) = T(0:i, 0:i) * w (upper triangular matrix-vector product).
		for j in 0 .. i {
			mut s := 0.0
			for l in j .. i {
				s += t[j + l * k] * w[l]
			}
			t[j + i * k] = s
		}
	}
}

// orgqr_blocked is the blocked equivalent of orgqr_cm: the reflectors are
// applied to the trailing columns nb at a time with matrix-matrix products
// whenever k exceeds the crossover nx.
fn orgqr_blocked(m int, n int, k int, mut a []f64, ao int, lda int, tau []f64, nb int, nx int) {
	if n <= 0 {
		return
	}
	if nb < 2 || nb >= k || nx >= k {
		orgqr_cm(m, n, k, mut a, ao, lda, tau)
		return
	}
	// Use blocked code for the first kk columns, unblocked for the rest.
	ki := ((k - nx - 1) / nb) * nb
	kk := math.min(k, ki + nb)
	// Columns kk..n-1 start with A(0:kk, kk:n) = 0.
	for j in kk .. n {
		for l in 0 .. kk {
			a[ao + l + j * lda] = 0.0
		}
	}
	if kk < n {
		tsub := unsafe { tau[kk..] }
		orgqr_cm(m - kk, n - kk, k - kk, mut a, ao + kk + kk * lda, lda, tsub)
	}
	mut t := []f64{len: nb * nb}
	mut vb := []f64{len: m * nb}
	mut w := []f64{len: nb * n}
	mut w2 := []f64{len: nb * n}
	mut i := ki
	for i >= 0 {
		ib := math.min(nb, k - i)
		rows := m - i
		nc := n - i - ib
		if nc > 0 {
			// Explicit unit lower trapezoidal V (rows×ib).
			for j in 0 .. ib {
				for r in 0 .. rows {
					vb[r + j * rows] = if r < j {
						0.0
					} else if r == j {
						1.0
					} else {
						a[ao + i + r + (i + j) * lda]
					}
				}
			}
			tsub := unsafe { tau[i..] }
			larft_cm(rows, ib, vb, tsub, mut t)
			mut c := unsafe { a[ao + i + (i + ib) * lda..] }
			// W = Vᵀ*C; W = T*W; C -= V*W.
			gemm_cm(.trans, .no_trans, ib, nc, rows, 1.0, vb, rows, c, lda, 0.0, mut
				w, ib)
			gemm_cm(.no_trans, .no_trans, ib, nc, ib, 1.0, t, ib, w, ib, 0.0, mut w2,
				ib)
			gemm_cm(.no_trans, .no_trans, rows, nc, ib, -1.0, vb, rows, w2, ib, 1.0, mut
				c, lda)
		}
		tsub := unsafe { tau[i..] }
		orgqr_cm(rows, ib, ib, mut a, ao + i + i * lda, lda, tsub)
		for j in i .. i + ib {
			for l in 0 .. i {
				a[ao + l + j * lda] = 0.0
			}
		}
		i -= nb
	}
}

// orglq_blocked is the blocked equivalent of orglq_cm.
fn orglq_blocked(m int, n int, k int, mut a []f64, ao int, lda int, tau []f64, nb int, nx int) {
	if m <= 0 {
		return
	}
	if nb < 2 || nb >= k || nx >= k {
		orglq_cm(m, n, k, mut a, ao, lda, tau)
		return
	}
	ki := ((k - nx - 1) / nb) * nb
	kk := math.min(k, ki + nb)
	// Rows kk..m-1 start with A(kk:m, 0:kk) = 0.
	for j in 0 .. kk {
		for l in kk .. m {
			a[ao + l + j * lda] = 0.0
		}
	}
	if kk < m {
		tsub := unsafe { tau[kk..] }
		orglq_cm(m - kk, n - kk, k - kk, mut a, ao + kk + kk * lda, lda, tsub)
	}
	mut t := []f64{len: nb * nb}
	mut vb := []f64{len: n * nb}
	mut w := []f64{len: m * nb}
	mut w2 := []f64{len: m * nb}
	mut i := ki
	for i >= 0 {
		ib := math.min(nb, k - i)
		ln := n - i
		r := m - i - ib
		if r > 0 {
			// Explicit transposed V (ln×ib): column j is reflector row i+j.
			for j in 0 .. ib {
				for cc in 0 .. ln {
					vb[cc + j * ln] = if cc < j {
						0.0
					} else if cc == j {
						1.0
					} else {
						a[ao + i + j + (i + cc) * lda]
					}
				}
			}
			tsub := unsafe { tau[i..] }
			larft_cm(ln, ib, vb, tsub, mut t)
			mut c := unsafe { a[ao + i + ib + i * lda..] }
			// C := C*(I - Vᵀ*Tᵀ*V): W = C*Vt; W = W*Tᵀ; C -= W*Vtᵀ.
			gemm_cm(.no_trans, .no_trans, r, ib, ln, 1.0, c, lda, vb, ln, 0.0, mut
				w, r)
			gemm_cm(.no_trans, .trans, r, ib, ib, 1.0, w, r, t, ib, 0.0, mut w2, r)
			gemm_cm(.no_trans, .trans, r, ln, ib, -1.0, w2, r, vb, ln, 1.0, mut c,
				lda)
		}
		tsub := unsafe { tau[i..] }
		orglq_cm(ib, ln, ib, mut a, ao + i + i * lda, lda, tsub)
		for j in 0 .. i {
			for l in i .. i + ib {
				a[ao + l + j * lda] = 0.0
			}
		}
		i -= nb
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
	nx := if vect == .generate_q { default_nx_orgq } else { default_nx_orgl }
	dorgbr_blocked(vect, m, n, k, mut a, lda, tau, default_nb, nx)
}

// dorgbr_blocked is dorgbr with an explicit block size nb and crossover nx for
// the blocked generation of the orthogonal factor. It is an internal routine
// exported for testing purposes.
pub fn dorgbr_blocked(vect GenOrtho, m int, n int, k int, mut a []f64, lda int, tau []f64, nb int, nx int) {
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
				orgqr_blocked(m, n, k, mut a, 0, lda, tau, nb, nx)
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
				orgqr_blocked(m - 1, m - 1, m - 1, mut a, 1 + lda, lda, tau, nb, nx)
			}
		}
		.generate_pt {
			if k < n {
				orglq_blocked(m, n, k, mut a, 0, lda, tau, nb, nx)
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
				orglq_blocked(n - 1, n - 1, n - 1, mut a, 1 + lda, lda, tau, nb, nx)
			}
		}
	}
}
