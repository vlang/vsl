module lapack64

import math

// reflect_left applies the elementary reflector H = I - tau*v*vᵀ from the left
// to the m×n column-major block of c that starts at offset co. v has length m.
fn reflect_left(m int, n int, v []f64, tau f64, mut c []f64, co int, ldc int) {
	if tau == 0 || m <= 0 || n <= 0 {
		return
	}
	if v.len < m || c.len < co + (n - 1) * ldc + m {
		panic(short_a)
	}
	unsafe {
		vp := &v[0]
		for j in 0 .. n {
			cp := &c[co + j * ldc]
			mut s0 := 0.0
			mut s1 := 0.0
			mut i := 0
			for ; i + 1 < m; i += 2 {
				s0 += vp[i] * cp[i]
				s1 += vp[i + 1] * cp[i + 1]
			}
			if i < m {
				s0 += vp[i] * cp[i]
			}
			sum := (s0 + s1) * tau
			for k in 0 .. m {
				cp[k] -= sum * vp[k]
			}
		}
	}
}

// reflect_right applies the elementary reflector H = I - tau*v*vᵀ from the
// right to the m×n column-major block of c that starts at offset co. v has
// length n.
fn reflect_right(m int, n int, v []f64, tau f64, mut c []f64, co int, ldc int) {
	if tau == 0 || m <= 0 || n <= 0 {
		return
	}
	if v.len < n || c.len < co + (n - 1) * ldc + m {
		panic(short_a)
	}
	mut w := []f64{len: m}
	unsafe {
		wp := &w[0]
		for j in 0 .. n {
			vj := v[j]
			if vj == 0 {
				continue
			}
			cp := &c[co + j * ldc]
			for i in 0 .. m {
				wp[i] += cp[i] * vj
			}
		}
		for j in 0 .. n {
			t := tau * v[j]
			if t == 0 {
				continue
			}
			cp := &c[co + j * ldc]
			for i in 0 .. m {
				cp[i] -= wp[i] * t
			}
		}
	}
}

// col_vec copies the unit-headed reflector vector stored in column-major a
// starting at offset off, with the given stride, into a new slice of length n.
fn unit_vec(n int, a []f64, off int, inc int) []f64 {
	mut v := []f64{len: n}
	if n == 0 {
		return v
	}
	v[0] = 1.0
	for i in 1 .. n {
		v[i] = a[off + i * inc]
	}
	return v
}

// dgebrd reduces a general m×n column-major matrix A to bidiagonal form
// B = Qᵀ*A*P by an orthogonal transformation.
//
// If m >= n, B is upper bidiagonal; if m < n, B is lower bidiagonal. On exit
// the diagonal and the first super-diagonal (m >= n) or sub-diagonal (m < n)
// of a contain B, the elements below (m >= n) or above (m < n) that
// bidiagonal hold the reflectors representing Q and the remaining elements
// hold the reflectors representing P. d has length min(m,n), e has length
// min(m,n)-1, and tauq and taup have length min(m,n).
//
// For min(m,n) above the crossover point (512) the reduction is blocked
// (nb = 32): dlabrd reduces a panel of nb rows and columns and the trailing
// matrix is updated with two matrix-matrix products; the remaining part is
// reduced with dgebd2.
pub fn dgebrd(m int, n int, mut a []f64, lda int, mut d []f64, mut e []f64, mut tauq []f64, mut taup []f64) {
	dgebrd_blocked(m, n, mut a, lda, mut d, mut e, mut tauq, mut taup, default_nb, default_nx_brd)
}

// dgebrd_blocked is dgebrd with an explicit block size nb and crossover nx.
// The blocked algorithm is used while more than nx rows/columns remain; use
// nb = 1 or nx >= min(m,n) to force the unblocked code. It is an internal
// routine exported for testing purposes.
pub fn dgebrd_blocked(m int, n int, mut a []f64, lda int, mut d []f64, mut e []f64, mut tauq []f64, mut taup []f64, nb_ int, nx_ int) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if lda < math.max(1, m) {
		panic(bad_ld_a)
	}
	minmn := math.min(m, n)
	if minmn == 0 {
		return
	}
	nb := math.max(nb_, 1)
	nx := math.max(nx_, nb)
	if nb == 1 || nx >= minmn {
		dgebd2(m, n, mut a, lda, mut d, mut e, mut tauq, mut taup)
		return
	}
	if a.len < (n - 1) * lda + m {
		panic(short_a)
	}
	if d.len < minmn {
		panic(short_d)
	}
	if e.len < minmn - 1 {
		panic(short_e)
	}
	if tauq.len < minmn {
		panic('lapack: insufficient length of tauq')
	}
	if taup.len < minmn {
		panic('lapack: insufficient length of taup')
	}
	ldx := m
	ldy := n
	mut xw := []f64{len: m * nb}
	mut yw := []f64{len: n * nb}
	mut i := 0
	for i < minmn - nx {
		mut asub := unsafe { a[i + i * lda..] }
		mut dsub := unsafe { d[i..] }
		mut esub := unsafe { e[i..] }
		mut tqsub := unsafe { tauq[i..] }
		mut tpsub := unsafe { taup[i..] }
		dlabrd(m - i, n - i, nb, mut asub, lda, mut dsub, mut esub, mut tqsub, mut tpsub, mut
			xw, ldx, mut yw, ldy)
		// Update the trailing submatrix A(i+nb:m, i+nb:n) := A - V*Yᵀ - X*Uᵀ.
		m2 := m - i - nb
		n2 := n - i - nb
		mut c22 := unsafe { a[i + nb + (i + nb) * lda..] }
		gemm_cm(.no_trans, .trans, m2, n2, nb, -1.0, a[i + nb + i * lda..], lda, yw[nb..],
			ldy, 1.0, mut c22, lda)
		gemm_cm(.no_trans, .no_trans, m2, n2, nb, -1.0, xw[nb..], ldx, a[i + (i + nb) * lda..],
			lda, 1.0, mut c22, lda)
		// Copy the bidiagonal entries back into A.
		if m >= n {
			for j in i .. i + nb {
				a[j + j * lda] = d[j]
				a[j + (j + 1) * lda] = e[j]
			}
		} else {
			for j in i .. i + nb {
				a[j + j * lda] = d[j]
				a[j + 1 + j * lda] = e[j]
			}
		}
		i += nb
	}
	// Reduce the remainder with the unblocked code.
	mut asub := unsafe { a[i + i * lda..] }
	mut dsub := unsafe { d[i..] }
	mut esub := unsafe { e[i..] }
	mut tqsub := unsafe { tauq[i..] }
	mut tpsub := unsafe { taup[i..] }
	dgebd2(m - i, n - i, mut asub, lda, mut dsub, mut esub, mut tqsub, mut tpsub)
}

// dgebd2 reduces a general m×n column-major matrix A to upper or lower
// bidiagonal form B by an orthogonal transformation Qᵀ*A*P = B using
// unblocked Householder reflections. See dgebrd for the storage conventions.
//
// dgebd2 is an internal routine. It is exported for testing purposes.
pub fn dgebd2(m int, n int, mut a []f64, lda int, mut d []f64, mut e []f64, mut tauq []f64, mut taup []f64) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if lda < math.max(1, m) {
		panic(bad_ld_a)
	}
	minmn := math.min(m, n)
	if minmn == 0 {
		return
	}
	if a.len < (n - 1) * lda + m {
		panic(short_a)
	}
	if d.len < minmn {
		panic(short_d)
	}
	if e.len < minmn - 1 {
		panic(short_e)
	}
	if tauq.len < minmn {
		panic('lapack: insufficient length of tauq')
	}
	if taup.len < minmn {
		panic('lapack: insufficient length of taup')
	}

	if m >= n {
		// Reduce to upper bidiagonal form.
		for i in 0 .. n {
			// Generate H_i to annihilate A[i+1:m, i].
			mut x := unsafe { a[math.min(i + 1, m - 1) + i * lda..] }
			beta, tq := dlarfg(m - i, a[i + i * lda], mut x, 1)
			d[i] = beta
			tauq[i] = tq
			if i < n - 1 {
				a[i + i * lda] = 1.0
				v := unit_vec(m - i, a, i + i * lda, 1)
				reflect_left(m - i, n - i - 1, v, tq, mut a, i + (i + 1) * lda, lda)
			}
			a[i + i * lda] = d[i]
			if i < n - 1 {
				// Generate G_i to annihilate A[i, i+2:n].
				mut y := unsafe { a[i + math.min(i + 2, n - 1) * lda..] }
				beta2, tp := dlarfg(n - i - 1, a[i + (i + 1) * lda], mut y, lda)
				e[i] = beta2
				taup[i] = tp
				a[i + (i + 1) * lda] = 1.0
				v := unit_vec(n - i - 1, a, i + (i + 1) * lda, lda)
				reflect_right(m - i - 1, n - i - 1, v, tp, mut a, i + 1 + (i + 1) * lda,
					lda)
				a[i + (i + 1) * lda] = e[i]
			} else {
				taup[i] = 0
			}
		}
		return
	}
	// Reduce to lower bidiagonal form.
	for i in 0 .. m {
		// Generate G_i to annihilate A[i, i+1:n].
		mut y := unsafe { a[i + math.min(i + 1, n - 1) * lda..] }
		beta, tp := dlarfg(n - i, a[i + i * lda], mut y, lda)
		d[i] = beta
		taup[i] = tp
		if i < m - 1 {
			a[i + i * lda] = 1.0
			v := unit_vec(n - i, a, i + i * lda, lda)
			reflect_right(m - i - 1, n - i, v, tp, mut a, i + 1 + i * lda, lda)
		}
		a[i + i * lda] = d[i]
		if i < m - 1 {
			// Generate H_i to annihilate A[i+2:m, i].
			mut x := unsafe { a[math.min(i + 2, m - 1) + i * lda..] }
			beta2, tq := dlarfg(m - i - 1, a[i + 1 + i * lda], mut x, 1)
			e[i] = beta2
			tauq[i] = tq
			a[i + 1 + i * lda] = 1.0
			v := unit_vec(m - i - 1, a, i + 1 + i * lda, 1)
			reflect_left(m - i - 1, n - i - 1, v, tq, mut a, i + 1 + (i + 1) * lda, lda)
			a[i + 1 + i * lda] = e[i]
		} else {
			tauq[i] = 0
		}
	}
}
