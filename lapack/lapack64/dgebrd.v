module lapack64

import math

// reflect_left applies the elementary reflector H = I - tau*v*vᵀ from the left
// to the m×n column-major block of c that starts at offset co. v has length m.
fn reflect_left(m int, n int, v []f64, tau f64, mut c []f64, co int, ldc int) {
	if tau == 0 || m <= 0 || n <= 0 {
		return
	}
	for j in 0 .. n {
		base := co + j * ldc
		mut sum := 0.0
		for i in 0 .. m {
			sum += v[i] * c[base + i]
		}
		sum *= tau
		for i in 0 .. m {
			c[base + i] -= sum * v[i]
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
	mut w := []f64{len: m}
	for j in 0 .. n {
		vj := v[j]
		if vj == 0 {
			continue
		}
		base := co + j * ldc
		for i in 0 .. m {
			w[i] += c[base + i] * vj
		}
	}
	for j in 0 .. n {
		t := tau * v[j]
		if t == 0 {
			continue
		}
		base := co + j * ldc
		for i in 0 .. m {
			c[base + i] -= w[i] * t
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
// This implementation is unblocked (it is equivalent to dgebd2).
pub fn dgebrd(m int, n int, mut a []f64, lda int, mut d []f64, mut e []f64, mut tauq []f64, mut taup []f64) {
	dgebd2(m, n, mut a, lda, mut d, mut e, mut tauq, mut taup)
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
