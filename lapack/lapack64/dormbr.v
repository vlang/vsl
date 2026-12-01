module lapack64

import math
import vsl.blas

// dormbr applies one of the orthogonal matrices Q or P produced by dgebrd to
// a general m×n column-major matrix C, from the left or from the right:
//
//	C := Q*C    C := Qᵀ*C    C := C*Q    C := C*Qᵀ    (vect = apply_q)
//	C := P*C    C := Pᵀ*C    C := C*P    C := C*Pᵀ    (vect = apply_p)
//
// left selects the side (Q*C or C*Q when true) and trans the transposed
// operator. nq is the order of the applied matrix: m if left, n otherwise.
// For apply_q, a is the nq×k (nq >= k) or nq×(nq-1) array of reflectors
// returned by dgebrd for a matrix with k columns; Q is the product of k
// reflectors if nq >= k and of nq-1 reflectors (stored one row lower) if
// nq < k. For apply_p, a is the k×nq array returned by dgebrd for a matrix
// with k rows; P is the product of k reflectors if nq > k and of nq-1
// reflectors (stored one column to the right) if nq <= k. tau holds the
// scalar factors (tauq or taup of dgebrd).
//
// The reflectors are applied in blocks of 32 with matrix-matrix products
// when there are more than 64 of them, otherwise one at a time.
pub fn dormbr(vect ApplyOrtho, left bool, trans bool, m int, n int, k int, a []f64, lda int, tau []f64, mut c []f64, ldc int) {
	dormbr_blocked(vect, left, trans, m, n, k, a, lda, tau, mut c, ldc, default_nb, 2 * default_nb)
}

// dormbr_blocked is dormbr with an explicit block size nb and crossover nx:
// the blocked code is used when there are more than nx reflectors and nb >= 2.
// It is an internal routine exported for testing purposes.
pub fn dormbr_blocked(vect ApplyOrtho, left bool, trans bool, m int, n int, k int, a []f64, lda int, tau []f64, mut c []f64, ldc int, nb int, nx int) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if k < 0 {
		panic(k_lt0)
	}
	nq := if left { m } else { n }
	if m == 0 || n == 0 || nq == 0 || k == 0 {
		return
	}
	if ldc < math.max(1, m) {
		panic(bad_ld_c)
	}
	if c.len < (n - 1) * ldc + m {
		panic(short_c)
	}
	mut shift := 0
	mut count := 0
	row_stored := vect == .apply_p
	if vect == .apply_q {
		if lda < math.max(1, nq) {
			panic(bad_ld_a)
		}
		if nq >= k {
			count = k
		} else {
			shift = 1
			count = nq - 1
		}
	} else {
		if lda < math.max(1, k) {
			panic(bad_ld_a)
		}
		if nq > k {
			count = k
		} else {
			shift = 1
			count = nq - 1
		}
	}
	if count <= 0 {
		return
	}
	if tau.len < count {
		panic(short_tau)
	}
	// Reflector i has its unit entry at position i+shift (a row of C when
	// applying from the left, a column of C from the right).
	forward := left == trans
	if nb >= 2 && count > nx {
		mut i0 := if forward { 0 } else { ((count - 1) / nb) * nb }
		for i0 >= 0 && i0 < count {
			ib := math.min(nb, count - i0)
			apply_block(left, trans, row_stored, m, n, nq, i0, ib, shift, a, lda, tau, mut
				c, ldc)
			if forward {
				i0 += nb
			} else {
				i0 -= nb
			}
		}
		return
	}
	mut v := []f64{len: nq}
	for step in 0 .. count {
		i := if forward { step } else { count - 1 - step }
		s := i + shift
		ln := nq - s
		if tau[i] == 0 {
			continue
		}
		v[0] = 1.0
		for t in 1 .. ln {
			v[t] = if row_stored { a[i + (s + t) * lda] } else { a[(s + t) + i * lda] }
		}
		if left {
			reflect_left(ln, n, v, tau[i], mut c, s, ldc)
		} else {
			reflect_right(m, ln, v, tau[i], mut c, s * ldc, ldc)
		}
	}
}

// apply_block applies the block reflector H = H_i0 ... H_{i0+ib-1}
// (H = I - V*T*Vᵀ), or its transpose, to C from the left or the right.
fn apply_block(left bool, trans bool, row_stored bool, m int, n int, nq int, i0 int, ib int, shift int, a []f64, lda int, tau []f64, mut c []f64, ldc int) {
	s0 := i0 + shift
	r := nq - s0
	mut vb := []f64{len: r * ib}
	for j in 0 .. ib {
		for t in 0 .. r {
			vb[t + j * r] = if t < j {
				0.0
			} else if t == j {
				1.0
			} else if row_stored {
				a[(i0 + j) + (s0 + t) * lda]
			} else {
				a[(s0 + t) + (i0 + j) * lda]
			}
		}
	}
	mut tm := []f64{len: ib * ib}
	tsub := unsafe { tau[i0..] }
	larft_cm(r, ib, vb, tsub, mut tm)
	tt := if trans { blas.Transpose.trans } else { blas.Transpose.no_trans }
	if left {
		mut w := []f64{len: ib * n}
		mut w2 := []f64{len: ib * n}
		mut cv := unsafe { c[s0..] }
		gemm_cm(.trans, .no_trans, ib, n, r, 1.0, vb, r, cv, ldc, 0.0, mut w, ib)
		gemm_cm(tt, .no_trans, ib, n, ib, 1.0, tm, ib, w, ib, 0.0, mut w2, ib)
		gemm_cm(.no_trans, .no_trans, r, n, ib, -1.0, vb, r, w2, ib, 1.0, mut cv, ldc)
	} else {
		mut w := []f64{len: m * ib}
		mut w2 := []f64{len: m * ib}
		mut cv := unsafe { c[s0 * ldc..] }
		gemm_cm(.no_trans, .no_trans, m, ib, r, 1.0, cv, ldc, vb, r, 0.0, mut w, m)
		gemm_cm(.no_trans, tt, m, ib, ib, 1.0, w, m, tm, ib, 0.0, mut w2, m)
		gemm_cm(.no_trans, .trans, m, r, ib, -1.0, w2, m, vb, r, 1.0, mut cv, ldc)
	}
}
