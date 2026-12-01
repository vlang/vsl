module lapack64

import math

// dgehd2 reduces a real general n×n column-major matrix A to upper Hessenberg
// form H by an orthogonal similarity transformation, Qᵀ*A*Q = H, using the
// unblocked algorithm.
//
// ilo and ihi are 1-based and must be the values returned by dgebal (or 1 and
// n if A was not balanced); A is assumed to be already upper triangular in
// rows and columns 1:ilo-1 and ihi+1:n. On exit the upper triangle and the
// first subdiagonal of a contain H; the elements below the first subdiagonal,
// with the array tau, represent Q as a product of elementary reflectors
//
//	Q = H(ilo) * H(ilo+1) * ... * H(ihi-1),    H(i) = I - tau[i-1]*v*vᵀ,
//
// where v[0:i] = 0, v[i] = 1 and v[i+1:ihi] is stored on exit in a[i+1:ihi, i-1]
// (1-based row and column indices). tau must have length at least n-1.
//
// The algorithm is the unblocked reduction of LAPACK DGEHD2 (BSD-3-Clause,
// University of Tennessee et al.), as ported in gonum/lapack.
pub fn dgehd2(n int, ilo int, ihi int, mut a []f64, lda int, mut tau []f64) {
	if n < 0 {
		panic(n_lt0)
	}
	if ilo < 1 || ilo > math.max(1, n) {
		panic(bad_ilo)
	}
	if ihi < math.min(ilo, n) || ihi > n {
		panic(bad_ihi)
	}
	if lda < math.max(1, n) {
		panic(bad_ld_a)
	}
	if n == 0 {
		return
	}
	if a.len < (n - 1) * lda + n {
		panic(short_a)
	}
	if tau.len < n - 1 {
		panic(short_tau)
	}
	il := ilo - 1
	ih := ihi - 1
	for i in 0 .. il {
		tau[i] = 0
	}
	for i in ih .. n - 1 {
		tau[i] = 0
	}
	if ih <= il {
		return
	}
	mut w := []f64{len: ih + 1}
	for i in il .. ih {
		// Householder reflector H(i) annihilating A[i+2:ihi, i].
		len_v := ih - i // length of v
		alpha := a[i + 1 + i * lda]
		mut t := 0.0
		mut beta := alpha
		if len_v > 1 {
			mut x := unsafe { a[math.min(i + 2, n - 1) + i * lda..] }
			beta, t = dlarfg(len_v, alpha, mut x, 1)
		}
		tau[i] = t
		a[i + 1 + i * lda] = 1.0
		if t != 0 {
			unsafe {
				ap := &a[0]
				vp := &ap[i + 1 + i * lda]
				// Apply H(i) to A[0:ihi+1, i+1:ihi+1] from the right: A = A - tau*(A*v)*vᵀ.
				m := ih + 1
				wp := &w[0]
				for r in 0 .. m {
					wp[r] = 0
				}
				for j in 0 .. len_v {
					vj := vp[j]
					if vj == 0 {
						continue
					}
					cp := &ap[(i + 1 + j) * lda]
					for r in 0 .. m {
						wp[r] += cp[r] * vj
					}
				}
				for j in 0 .. len_v {
					tv := t * vp[j]
					if tv == 0 {
						continue
					}
					cp := &ap[(i + 1 + j) * lda]
					for r in 0 .. m {
						cp[r] -= wp[r] * tv
					}
				}
				// Apply H(i) to A[i+1:ihi+1, i+1:n] from the left: A = A - tau*v*(vᵀ*A).
				for j in i + 1 .. n {
					cp := &ap[i + 1 + j * lda]
					mut s0 := 0.0
					mut s1 := 0.0
					mut k := 0
					for ; k + 1 < len_v; k += 2 {
						s0 += vp[k] * cp[k]
						s1 += vp[k + 1] * cp[k + 1]
					}
					if k < len_v {
						s0 += vp[k] * cp[k]
					}
					sum := (s0 + s1) * t
					for k2 in 0 .. len_v {
						cp[k2] -= sum * vp[k2]
					}
				}
			}
		}
		a[i + 1 + i * lda] = beta
	}
}

// dgehrd reduces a real general n×n column-major matrix A to upper Hessenberg
// form H = Qᵀ*A*Q (see dgehd2 for the meaning of ilo, ihi, a and tau).
//
// The reduction uses the unblocked Householder algorithm.
//
// It returns 0 on success and -i if the i-th argument had an illegal value.
pub fn dgehrd(n int, ilo int, ihi int, mut a []f64, lda int, mut tau []f64) int {
	if n < 0 {
		return -1
	}
	if ilo < 1 || ilo > math.max(1, n) {
		return -2
	}
	if ihi < math.min(ilo, n) || ihi > n {
		return -3
	}
	if lda < math.max(1, n) {
		return -5
	}
	if n == 0 {
		return 0
	}
	if tau.len < n - 1 {
		return -6
	}
	dgehd2(n, ilo, ihi, mut a, lda, mut tau)
	return 0
}

// dorghr generates the real orthogonal n×n column-major matrix Q determined by
// dgehrd, Q = H(ilo) * H(ilo+1) * ... * H(ihi-1). a and tau must be the output
// of dgehrd with the same n, ilo and ihi; on exit a contains Q.
pub fn dorghr(n int, ilo int, ihi int, mut a []f64, lda int, tau []f64) {
	if n < 0 {
		panic(n_lt0)
	}
	if ilo < 1 || ilo > math.max(1, n) {
		panic(bad_ilo)
	}
	if ihi < math.min(ilo, n) || ihi > n {
		panic(bad_ihi)
	}
	if lda < math.max(1, n) {
		panic(bad_ld_a)
	}
	if n == 0 {
		return
	}
	if a.len < (n - 1) * lda + n {
		panic(short_a)
	}
	if tau.len < n - 1 {
		panic(short_tau)
	}
	il := ilo - 1
	ih := ihi - 1
	// Shift the vectors which define the reflectors one column to the right,
	// and set the first ilo and the last n-ihi rows and columns to those of
	// the unit matrix.
	for j := ih; j > il; j-- {
		for i in 0 .. j {
			a[i + j * lda] = 0
		}
		for i in j + 1 .. ih + 1 {
			a[i + j * lda] = a[i + (j - 1) * lda]
		}
		for i in ih + 1 .. n {
			a[i + j * lda] = 0
		}
	}
	for j in 0 .. il + 1 {
		for i in 0 .. n {
			a[i + j * lda] = 0
		}
		a[j + j * lda] = 1
	}
	for j in ih + 1 .. n {
		for i in 0 .. n {
			a[i + j * lda] = 0
		}
		a[j + j * lda] = 1
	}
	nh := ih - il
	if nh > 0 {
		orgqr_cm(nh, nh, nh, mut a, il + 1 + (il + 1) * lda, lda, tau[il..])
	}
}
