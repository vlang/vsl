module lapack64

import math
import vsl.blas

// Default block size and crossover points of the blocked bidiagonal
// reduction and of the blocked generation of orthogonal factors: a blocked
// algorithm is used only while more than nx rows/columns remain. The values
// were measured with the pure-V kernels (single thread, -prod): the unblocked
// loops are already bounded by memory bandwidth, so the matrix-matrix updates
// only pay off for large matrices (dgebrd from about 1000, generating Q from
// about 256 and generating Pᵀ, which walks rows with a stride, from about
// 1000).
const default_nb = 32
const default_nx_brd = 512
const default_nx_orgq = 256
const default_nx_orgl = 768

// gemv_n computes y = alpha*A*x + beta*y for the m×n column-major block of a
// that starts at offset ao. x has n elements starting at xo with stride incx,
// y has m elements starting at yo with stride incy. Like reference BLAS it
// returns without touching y when m == 0 or n == 0.
fn gemv_n(m int, n int, alpha f64, a []f64, ao int, lda int, x []f64, xo int, incx int, beta f64, mut y []f64, yo int, incy int) {
	if m <= 0 || n <= 0 {
		return
	}
	if beta != 1.0 {
		if incy == 1 {
			if beta == 0.0 {
				for i in 0 .. m {
					y[yo + i] = 0.0
				}
			} else {
				for i in 0 .. m {
					y[yo + i] *= beta
				}
			}
		} else {
			for i in 0 .. m {
				y[yo + i * incy] = if beta == 0.0 { 0.0 } else { y[yo + i * incy] * beta }
			}
		}
	}
	if alpha == 0.0 {
		return
	}
	if incy == 1 {
		// Process four columns at a time to cut the passes over y. Raw
		// pointers avoid per-element bounds checks in the hot loops.
		if a.len < ao + (n - 1) * lda + m || y.len < yo + m {
			panic(short_a)
		}
		unsafe {
			yp := &y[yo]
			mut j := 0
			for ; j + 3 < n; j += 4 {
				t0 := alpha * x[xo + j * incx]
				t1 := alpha * x[xo + (j + 1) * incx]
				t2 := alpha * x[xo + (j + 2) * incx]
				t3 := alpha * x[xo + (j + 3) * incx]
				c0 := &a[ao + j * lda]
				c1 := &a[ao + (j + 1) * lda]
				c2 := &a[ao + (j + 2) * lda]
				c3 := &a[ao + (j + 3) * lda]
				for i in 0 .. m {
					yp[i] += t0 * c0[i] + t1 * c1[i] + t2 * c2[i] + t3 * c3[i]
				}
			}
			for ; j < n; j++ {
				t0 := alpha * x[xo + j * incx]
				c0 := &a[ao + j * lda]
				for i in 0 .. m {
					yp[i] += t0 * c0[i]
				}
			}
		}
		return
	}
	for j in 0 .. n {
		t := alpha * x[xo + j * incx]
		if t == 0.0 {
			continue
		}
		c0 := ao + j * lda
		for i in 0 .. m {
			y[yo + i * incy] += t * a[c0 + i]
		}
	}
}

// gemv_t computes y = alpha*Aᵀ*x + beta*y for the m×n column-major block of a
// that starts at offset ao. x has m elements starting at xo with stride incx,
// y has n elements starting at yo with stride incy. It returns without
// touching y when m == 0 or n == 0.
fn gemv_t(m int, n int, alpha f64, a []f64, ao int, lda int, x []f64, xo int, incx int, beta f64, mut y []f64, yo int, incy int) {
	if m <= 0 || n <= 0 {
		return
	}
	for j in 0 .. n {
		c0 := ao + j * lda
		mut s0 := 0.0
		if incx == 1 {
			if a.len < c0 + m || x.len < xo + m {
				panic(short_a)
			}
			unsafe {
				ap := &a[c0]
				xp := &x[xo]
				mut s1 := 0.0
				mut s2 := 0.0
				mut s3 := 0.0
				mut i := 0
				for ; i + 3 < m; i += 4 {
					s0 += ap[i] * xp[i]
					s1 += ap[i + 1] * xp[i + 1]
					s2 += ap[i + 2] * xp[i + 2]
					s3 += ap[i + 3] * xp[i + 3]
				}
				for ; i < m; i++ {
					s0 += ap[i] * xp[i]
				}
				s0 += s1 + s2 + s3
			}
		} else {
			for i in 0 .. m {
				s0 += a[c0 + i] * x[xo + i * incx]
			}
		}
		yj := yo + j * incy
		y[yj] = alpha * s0 + if beta == 0.0 { 0.0 } else { beta * y[yj] }
	}
}

fn scal_off(n int, alpha f64, mut x []f64, xo int) {
	for i in 0 .. n {
		x[xo + i] *= alpha
	}
}

// gemm_cm computes C = alpha*op(A)*op(B) + beta*C for column-major matrices
// by mapping onto the row-major vsl blas.dgemm: Cᵀ = op(B)ᵀ*op(A)ᵀ. The
// matrices are given as (already offset) slices.
fn gemm_cm(ta blas.Transpose, tb blas.Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int) {
	if m <= 0 || n <= 0 {
		return
	}
	blas.dgemm(tb, ta, n, m, k, alpha, b, ldb, a, lda, beta, mut c, ldc)
}

// dlabrd reduces the first nb rows and columns of the m×n column-major
// matrix A to (upper if m >= n, lower otherwise) bidiagonal form by an
// orthogonal transformation Qᵀ*A*P and returns the matrices X (m×nb, leading
// dimension ldx) and Y (n×nb, leading dimension ldy) needed to apply the
// transformation to the unreduced part of A:
//
//	A := A - V*Yᵀ - X*Uᵀ
//
// where V and U are the reflector vectors stored in a. d, e, tauq and taup
// receive the bidiagonal entries and the reflector scalars of the first nb
// steps. On exit A(i,i) (m >= n) or A(i,i+1)... hold unit entries of the
// reflectors, the caller (dgebrd) restores the bidiagonal entries after the
// trailing update.
//
// dlabrd is an internal routine. It is exported for testing purposes.
pub fn dlabrd(m int, n int, nb int, mut a []f64, lda int, mut d []f64, mut e []f64, mut tauq []f64, mut taup []f64, mut x []f64, ldx int, mut y []f64, ldy int) {
	if m <= 0 || n <= 0 {
		return
	}
	if m >= n {
		for i in 0 .. nb {
			// Update A(i:m, i).
			gemv_n(m - i, i, -1.0, a, i, lda, y, i, ldy, 1.0, mut a, i + i * lda, 1)
			gemv_n(m - i, i, -1.0, x, i, ldx, a, i * lda, 1, 1.0, mut a, i + i * lda,
				1)
			// Generate the reflection Q(i) to annihilate A(i+1:m, i).
			mut xv := unsafe { a[math.min(i + 1, m - 1) + i * lda..] }
			beta, tq := dlarfg(m - i, a[i + i * lda], mut xv, 1)
			d[i] = beta
			tauq[i] = tq
			if i < n - 1 {
				a[i + i * lda] = 1.0
				// Compute Y(i+1:n, i).
				gemv_t(m - i, n - i - 1, 1.0, a, i + (i + 1) * lda, lda, a, i + i * lda,
					1, 0.0, mut y, i + 1 + i * ldy, 1)
				gemv_t(m - i, i, 1.0, a, i, lda, a, i + i * lda, 1, 0.0, mut y, i * ldy,
					1)
				gemv_n(n - i - 1, i, -1.0, y, i + 1, ldy, y, i * ldy, 1, 1.0, mut y,
					i + 1 + i * ldy, 1)
				gemv_t(m - i, i, 1.0, x, i, ldx, a, i + i * lda, 1, 0.0, mut y, i * ldy,
					1)
				gemv_t(i, n - i - 1, -1.0, a, (i + 1) * lda, lda, y, i * ldy, 1, 1.0, mut
					y, i + 1 + i * ldy, 1)
				scal_off(n - i - 1, tq, mut y, i + 1 + i * ldy)
				// Update A(i, i+1:n).
				gemv_n(n - i - 1, i + 1, -1.0, y, i + 1, ldy, a, i, lda, 1.0, mut a,
					i + (i + 1) * lda, lda)
				gemv_t(i, n - i - 1, -1.0, a, (i + 1) * lda, lda, x, i, ldx, 1.0, mut a,
					i + (i + 1) * lda, lda)
				// Generate the reflection G(i) to annihilate A(i, i+2:n).
				mut yv := unsafe { a[i + math.min(i + 2, n - 1) * lda..] }
				beta2, tp := dlarfg(n - i - 1, a[i + (i + 1) * lda], mut yv, lda)
				e[i] = beta2
				taup[i] = tp
				a[i + (i + 1) * lda] = 1.0
				// Compute X(i+1:m, i).
				gemv_n(m - i - 1, n - i - 1, 1.0, a, i + 1 + (i + 1) * lda, lda, a,
					i + (i + 1) * lda, lda, 0.0, mut x, i + 1 + i * ldx, 1)
				gemv_t(n - i - 1, i + 1, 1.0, y, i + 1, ldy, a, i + (i + 1) * lda, lda,
					0.0, mut x, i * ldx, 1)
				gemv_n(m - i - 1, i + 1, -1.0, a, i + 1, lda, x, i * ldx, 1, 1.0, mut x,
					i + 1 + i * ldx, 1)
				gemv_n(i, n - i - 1, 1.0, a, (i + 1) * lda, lda, a, i + (i + 1) * lda,
					lda, 0.0, mut x, i * ldx, 1)
				gemv_n(m - i - 1, i, -1.0, x, i + 1, ldx, x, i * ldx, 1, 1.0, mut x,
					i + 1 + i * ldx, 1)
				scal_off(m - i - 1, tp, mut x, i + 1 + i * ldx)
			} else {
				taup[i] = 0.0
			}
		}
		return
	}
	for i in 0 .. nb {
		// Update A(i, i:n).
		gemv_n(n - i, i, -1.0, y, i, ldy, a, i, lda, 1.0, mut a, i + i * lda, lda)
		gemv_t(i, n - i, -1.0, a, i * lda, lda, x, i, ldx, 1.0, mut a, i + i * lda,
			lda)
		// Generate the reflection G(i) to annihilate A(i, i+1:n).
		mut yv := unsafe { a[i + math.min(i + 1, n - 1) * lda..] }
		beta, tp := dlarfg(n - i, a[i + i * lda], mut yv, lda)
		d[i] = beta
		taup[i] = tp
		if i < m - 1 {
			a[i + i * lda] = 1.0
			// Compute X(i+1:m, i).
			gemv_n(m - i - 1, n - i, 1.0, a, i + 1 + i * lda, lda, a, i + i * lda,
				lda, 0.0, mut x, i + 1 + i * ldx, 1)
			gemv_t(n - i, i, 1.0, y, i, ldy, a, i + i * lda, lda, 0.0, mut x, i * ldx,
				1)
			gemv_n(m - i - 1, i, -1.0, a, i + 1, lda, x, i * ldx, 1, 1.0, mut x,
				i + 1 + i * ldx, 1)
			gemv_n(i, n - i, 1.0, a, i * lda, lda, a, i + i * lda, lda, 0.0, mut x,
				i * ldx, 1)
			gemv_n(m - i - 1, i, -1.0, x, i + 1, ldx, x, i * ldx, 1, 1.0, mut x,
				i + 1 + i * ldx, 1)
			scal_off(m - i - 1, tp, mut x, i + 1 + i * ldx)
			// Update A(i+1:m, i).
			gemv_n(m - i - 1, i, -1.0, a, i + 1, lda, y, i, ldy, 1.0, mut a, i + 1 + i * lda,
				1)
			gemv_n(m - i - 1, i + 1, -1.0, x, i + 1, ldx, a, i * lda, 1, 1.0, mut a,
				i + 1 + i * lda, 1)
			// Generate the reflection H(i) to annihilate A(i+2:m, i).
			mut xv := unsafe { a[math.min(i + 2, m - 1) + i * lda..] }
			beta2, tq := dlarfg(m - i - 1, a[i + 1 + i * lda], mut xv, 1)
			e[i] = beta2
			tauq[i] = tq
			a[i + 1 + i * lda] = 1.0
			// Compute Y(i+1:n, i).
			gemv_t(m - i - 1, n - i - 1, 1.0, a, i + 1 + (i + 1) * lda, lda, a, i + 1 + i * lda,
				1, 0.0, mut y, i + 1 + i * ldy, 1)
			gemv_t(m - i - 1, i, 1.0, a, i + 1, lda, a, i + 1 + i * lda, 1, 0.0, mut y,
				i * ldy, 1)
			gemv_n(n - i - 1, i, -1.0, y, i + 1, ldy, y, i * ldy, 1, 1.0, mut y, i + 1 + i * ldy,
				1)
			gemv_t(m - i - 1, i + 1, 1.0, x, i + 1, ldx, a, i + 1 + i * lda, 1, 0.0, mut y,
				i * ldy, 1)
			gemv_t(i + 1, n - i - 1, -1.0, a, (i + 1) * lda, lda, y, i * ldy, 1, 1.0, mut
				y, i + 1 + i * ldy, 1)
			scal_off(n - i - 1, tq, mut y, i + 1 + i * ldy)
		} else {
			tauq[i] = 0.0
		}
	}
}
