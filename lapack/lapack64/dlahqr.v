module lapack64

import math

// dlahqr computes the eigenvalues and, optionally, the Schur factorization of
// the active block H[ilo:ihi+1, ilo:ihi+1] of an upper Hessenberg n×n
// column-major matrix using the double-shift Francis QR algorithm.
//
// ilo, ihi, iloz and ihiz are 0-based and inclusive. It is assumed that H is
// already upper quasi-triangular in rows and columns ihi+1:n, and that
// H[ilo, ilo-1] = 0 (unless ilo == 0).
//
// If wantt is true the full Schur form T is computed (otherwise only the
// diagonal blocks are valid); if wantz is true the orthogonal transformation
// is accumulated into rows iloz:ihiz+1 of z. wr and wi (length >= n) receive
// the real and imaginary parts of the computed eigenvalues of the block;
// complex conjugate pairs are stored consecutively with positive imaginary
// part first. For each 2×2 block that stays on the diagonal the block is
// returned in standardized form (see dlanv2).
//
// It returns 0 on success. If it returns i > 0 the QR algorithm failed to
// compute all the eigenvalues of rows ilo:i (0-based, i being 1-based count
// of the last unconverged eigenvalue); the elements wr[i:ihi+1] hold the
// eigenvalues that were found.
//
// The algorithm is LAPACK DLAHQR (BSD-3-Clause, University of Tennessee et
// al.) with the Ahues-Tisseur deflation criterion and the iteration counter
// reset of LAPACK 3.10, following the gonum/lapack port. The inner loops use
// raw pointers to avoid bounds-check overhead.
pub fn dlahqr(wantt bool, wantz bool, n int, ilo int, ihi int, mut h []f64, ldh int, mut wr []f64, mut wi []f64, iloz int, ihiz int, mut z []f64, ldz int) int {
	if n < 0 {
		panic(n_lt0)
	}
	if ilo < 0 || ilo > math.max(0, n - 1) {
		panic(bad_ilo)
	}
	if ihi < math.min(ilo, n - 1) || ihi >= n {
		panic(bad_ihi)
	}
	if ldh < math.max(1, n) {
		panic(bad_ld_h)
	}
	if wantz && (iloz < 0 || iloz > ilo) {
		panic(bad_iloz)
	}
	if wantz && (ihiz < ihi || ihiz >= n) {
		panic(bad_ihiz)
	}
	if wantz && ldz < math.max(1, n) {
		panic(bad_ld_z)
	}
	if n == 0 {
		return 0
	}
	if h.len < (n - 1) * ldh + n {
		panic(short_h)
	}
	if wr.len < n {
		panic(short_wr)
	}
	if wi.len < n {
		panic(short_wi)
	}
	if wantz && z.len < (n - 1) * ldz + n {
		panic(short_z)
	}
	if ilo == ihi {
		wr[ilo] = h[ilo + ilo * ldh]
		wi[ilo] = 0
		return 0
	}
	hp := unsafe { &h[0] }
	zp := if wantz { unsafe { &z[0] } } else { hp }
	// Clear out the trash.
	for j in ilo .. ihi - 2 {
		unsafe {
			hp[j + 2 + j * ldh] = 0
			hp[j + 3 + j * ldh] = 0
		}
	}
	if ilo <= ihi - 2 {
		h[ihi + (ihi - 2) * ldh] = 0
	}
	nh := ihi - ilo + 1
	nz := ihiz - iloz + 1
	safmin := dlamch_s
	ulp := dlamch_p
	smlnum := safmin * (f64(nh) / ulp)
	// i1 and i2 are the indices of the first row and last column of H to
	// which transformations must be applied. If eigenvalues only are being
	// computed, i1 and i2 are set inside the main loop.
	mut i1 := 0
	mut i2 := n - 1
	itmax := 30 * math.max(10, nh)
	mut kdefl := 0
	dat1 := 3.0 / 4.0
	dat2 := -0.4375
	kexsh := 10
	mut v := [3]f64{}
	// The main loop begins here. i is the loop index and decreases from ihi
	// to ilo in steps of 1 or 2. Each iteration of the loop works with the
	// active submatrix in rows and columns l to i. Eigenvalues i+1 to ihi
	// have already converged. Either l = ilo or H[l,l-1] is negligible so
	// that the matrix splits.
	mut i := ihi
	for i >= ilo {
		mut l := ilo
		mut converged := false
		for its := 0; its <= itmax; its++ {
			// Look for a single small subdiagonal element.
			mut k := i
			for k > l {
				unsafe {
					hk := math.abs(hp[k + (k - 1) * ldh])
					if hk <= smlnum {
						break
					}
					mut tst := math.abs(hp[k - 1 + (k - 1) * ldh]) + math.abs(hp[k + k * ldh])
					if tst == 0 {
						if k - 2 >= ilo {
							tst += math.abs(hp[k - 1 + (k - 2) * ldh])
						}
						if k + 1 <= ihi {
							tst += math.abs(hp[k + 1 + k * ldh])
						}
					}
					// The following is a conservative small subdiagonal
					// deflation criterion due to Ahues & Tisseur (LAWN 122, 1997).
					if hk <= ulp * tst {
						hkm1k := math.abs(hp[k - 1 + k * ldh])
						ab := math.max(hk, hkm1k)
						ba := math.min(hk, hkm1k)
						dkk := math.abs(hp[k + k * ldh])
						dd := math.abs(hp[k - 1 + (k - 1) * ldh] - hp[k + k * ldh])
						aa := math.max(dkk, dd)
						bb := math.min(dkk, dd)
						s := aa + ab
						if ba * (ab / s) <= math.max(smlnum, ulp * (bb * (aa / s))) {
							break
						}
					}
				}
				k--
			}
			l = k
			if l > ilo {
				// H[l,l-1] is negligible.
				h[l + (l - 1) * ldh] = 0
			}
			// Exit from the loop if a submatrix of order 1 or 2 has split off.
			if l >= i - 1 {
				converged = true
				break
			}
			kdefl++
			// Now the active submatrix is in rows and columns l to i. If
			// eigenvalues only are being computed, only the active submatrix
			// need be transformed.
			if !wantt {
				i1 = l
				i2 = i
			}
			mut h11 := 0.0
			mut h21 := 0.0
			mut h12 := 0.0
			mut h22 := 0.0
			if kdefl % (2 * kexsh) == 0 {
				// Exceptional shift.
				s := math.abs(h[i + (i - 1) * ldh]) + math.abs(h[i - 1 + (i - 2) * ldh])
				h11 = dat1 * s + h[i + i * ldh]
				h12 = dat2 * s
				h21 = s
				h22 = h11
			} else if kdefl % kexsh == 0 {
				// Exceptional shift.
				s := math.abs(h[l + 1 + l * ldh]) + math.abs(h[l + 2 + (l + 1) * ldh])
				h11 = dat1 * s + h[l + l * ldh]
				h12 = dat2 * s
				h21 = s
				h22 = h11
			} else {
				// Prepare to use Francis' double shift (i.e., 2nd degree
				// generalized Rayleigh quotient).
				h11 = h[i - 1 + (i - 1) * ldh]
				h21 = h[i + (i - 1) * ldh]
				h12 = h[i - 1 + i * ldh]
				h22 = h[i + i * ldh]
			}
			s0 := math.abs(h11) + math.abs(h12) + math.abs(h21) + math.abs(h22)
			mut rt1r := 0.0
			mut rt1i := 0.0
			mut rt2r := 0.0
			mut rt2i := 0.0
			if s0 != 0 {
				h11 /= s0
				h21 /= s0
				h12 /= s0
				h22 /= s0
				tr := (h11 + h22) / 2
				det := (h11 - tr) * (h22 - tr) - h12 * h21
				rtdisc := math.sqrt(math.abs(det))
				if det >= 0 {
					// Complex conjugate shifts.
					rt1r = tr * s0
					rt2r = rt1r
					rt1i = rtdisc * s0
					rt2i = -rt1i
				} else {
					// Real shifts (use only one of them).
					rt1r = tr + rtdisc
					rt2r = tr - rtdisc
					if math.abs(rt1r - h22) <= math.abs(rt2r - h22) {
						rt1r *= s0
						rt2r = rt1r
					} else {
						rt2r *= s0
						rt1r = rt2r
					}
					rt1i = 0
					rt2i = 0
				}
			}
			// Look for two consecutive small subdiagonal elements.
			mut m := i - 2
			unsafe {
				for ; m >= l; m-- {
					// Determine the effect of starting the double-shift QR
					// iteration at row m, and see if this would make H[m,m-1]
					// negligible. (The following uses scaling to avoid
					// overflows and most underflows.)
					h21s0 := hp[m + 1 + m * ldh]
					hmm := hp[m + m * ldh]
					s := math.abs(hmm - rt2r) + math.abs(rt2i) + math.abs(h21s0)
					h21s := h21s0 / s
					v[0] = h21s * hp[m + (m + 1) * ldh] + (hmm - rt1r) * ((hmm - rt2r) / s) - rt1i * (rt2i / s)
					v[1] = h21s * (hmm + hp[m + 1 + (m + 1) * ldh] - rt1r - rt2r)
					v[2] = h21s * hp[m + 2 + (m + 1) * ldh]
					sv := math.abs(v[0]) + math.abs(v[1]) + math.abs(v[2])
					v[0] /= sv
					v[1] /= sv
					v[2] /= sv
					if m == l {
						break
					}
					h00 := hp[m - 1 + (m - 1) * ldh]
					h10 := hp[m + (m - 1) * ldh]
					hm22 := hp[m + 1 + (m + 1) * ldh]
					if math.abs(h10) * (math.abs(v[1]) + math.abs(v[2])) <= ulp * math.abs(v[0]) * (math.abs(h00) + math.abs(hmm) + math.abs(hm22)) {
						break
					}
				}
			}
			// Double-shift QR step.
			for k2 := m; k2 < i; k2++ {
				// The first iteration of this loop determines a reflection G
				// from the vector v and applies it from left and right to H,
				// thus creating a nonzero bulge below the subdiagonal. Each
				// subsequent iteration determines a reflection G to restore
				// the Hessenberg form in the (k-1)th column, and thus chases
				// the bulge one step toward the bottom of the active
				// submatrix. nr is the order of G.
				nr := math.min(3, i - k2 + 1)
				if k2 > m {
					for r in 0 .. nr {
						v[r] = h[k2 + r + (k2 - 1) * ldh]
					}
				}
				beta, t1 := larfg_small(nr, mut v)
				if k2 > m {
					h[k2 + (k2 - 1) * ldh] = beta
					h[k2 + 1 + (k2 - 1) * ldh] = 0
					if k2 < i - 1 {
						h[k2 + 2 + (k2 - 1) * ldh] = 0
					}
				} else if m > l {
					// Use the following instead of H[k,k-1] = -H[k,k-1] to
					// avoid a bug when v[1] and v[2] underflow.
					h[k2 + (k2 - 1) * ldh] *= 1 - t1
				}
				v2 := v[1]
				t2 := t1 * v2
				if nr == 3 {
					v3 := v[2]
					t3 := t1 * v3
					// Apply G from the left to transform the rows of the
					// matrix in columns k to i2.
					unsafe {
						for j in k2 .. i2 + 1 {
							cp := &hp[j * ldh]
							sum := cp[k2] + v2 * cp[k2 + 1] + v3 * cp[k2 + 2]
							cp[k2] -= sum * t1
							cp[k2 + 1] -= sum * t2
							cp[k2 + 2] -= sum * t3
						}
						// Apply G from the right to transform the columns of
						// the matrix in rows i1 to min(k+3,i).
						jmax := math.min(k2 + 3, i)
						c0 := &hp[k2 * ldh]
						c1 := &hp[(k2 + 1) * ldh]
						c2 := &hp[(k2 + 2) * ldh]
						for j in i1 .. jmax + 1 {
							sum := c0[j] + v2 * c1[j] + v3 * c2[j]
							c0[j] -= sum * t1
							c1[j] -= sum * t2
							c2[j] -= sum * t3
						}
						if wantz {
							// Accumulate transformations in the matrix Z.
							z0 := &zp[k2 * ldz]
							z1 := &zp[(k2 + 1) * ldz]
							z2 := &zp[(k2 + 2) * ldz]
							for j in iloz .. iloz + nz {
								sum := z0[j] + v2 * z1[j] + v3 * z2[j]
								z0[j] -= sum * t1
								z1[j] -= sum * t2
								z2[j] -= sum * t3
							}
						}
					}
				} else if nr == 2 {
					unsafe {
						for j in k2 .. i2 + 1 {
							cp := &hp[j * ldh]
							sum := cp[k2] + v2 * cp[k2 + 1]
							cp[k2] -= sum * t1
							cp[k2 + 1] -= sum * t2
						}
						c0 := &hp[k2 * ldh]
						c1 := &hp[(k2 + 1) * ldh]
						for j in i1 .. i + 1 {
							sum := c0[j] + v2 * c1[j]
							c0[j] -= sum * t1
							c1[j] -= sum * t2
						}
						if wantz {
							z0 := &zp[k2 * ldz]
							z1 := &zp[(k2 + 1) * ldz]
							for j in iloz .. iloz + nz {
								sum := z0[j] + v2 * z1[j]
								z0[j] -= sum * t1
								z1[j] -= sum * t2
							}
						}
					}
				}
			}
		}
		if !converged {
			// Failure to converge in remaining number of iterations.
			return i + 1
		}
		if l == i {
			// H[i,i-1] is negligible: one eigenvalue has converged.
			wr[i] = h[i + i * ldh]
			wi[i] = 0
		} else if l == i - 1 {
			// H[i-1,i-2] is negligible: a pair of eigenvalues have converged.
			// Transform the 2×2 submatrix to standard Schur form, and compute
			// and store the eigenvalues.
			aa, bb, cc, dd, rt1r, rt1i, rt2r, rt2i, cs, sn := dlanv2(h[i - 1 + (i - 1) * ldh],
				h[i - 1 + i * ldh], h[i + (i - 1) * ldh], h[i + i * ldh])
			h[i - 1 + (i - 1) * ldh] = aa
			h[i - 1 + i * ldh] = bb
			h[i + (i - 1) * ldh] = cc
			h[i + i * ldh] = dd
			wr[i - 1] = rt1r
			wi[i - 1] = rt1i
			wr[i] = rt2r
			wi[i] = rt2i
			unsafe {
				if wantt {
					// Apply the transformation to the rest of H.
					for j in i + 1 .. i2 + 1 {
						cp := &hp[j * ldh]
						x := cp[i - 1]
						y := cp[i]
						cp[i - 1] = cs * x + sn * y
						cp[i] = cs * y - sn * x
					}
					c0 := &hp[(i - 1) * ldh]
					c1 := &hp[i * ldh]
					for j in i1 .. i - 1 {
						x := c0[j]
						y := c1[j]
						c0[j] = cs * x + sn * y
						c1[j] = cs * y - sn * x
					}
				}
				if wantz {
					z0 := &zp[(i - 1) * ldz]
					z1 := &zp[i * ldz]
					for j in iloz .. iloz + nz {
						x := z0[j]
						y := z1[j]
						z0[j] = cs * x + sn * y
						z1[j] = cs * y - sn * x
					}
				}
			}
		}
		// Reset deflation counter.
		kdefl = 0
		// Return to start of the main loop with new value of i.
		i = l - 1
	}
	return 0
}

// larfg_small generates an elementary reflector H = I - tau*w*wᵀ of order
// nr <= 3 such that H*[v[0]; v[1:nr]] = [beta; 0] with w[0] = 1. On exit
// v[1:nr] holds w[1:nr] and the function returns (beta, tau). It is dlarfg
// specialised to tiny vectors without BLAS call overhead.
fn larfg_small(nr int, mut v [3]f64) (f64, f64) {
	if nr <= 1 {
		return v[0], 0
	}
	mut xnorm := 0.0
	if nr == 2 {
		xnorm = math.abs(v[1])
	} else {
		xnorm = math.hypot(v[1], v[2])
	}
	if xnorm == 0 {
		return v[0], 0
	}
	alpha := v[0]
	mut beta := -math.copysign(dlapy2(alpha, xnorm), alpha)
	safmin := dlamch_s / dlamch_e
	mut knt := 0
	mut alpha_ := alpha
	if math.abs(beta) < safmin {
		rsafmn := 1 / safmin
		for {
			knt++
			for r in 1 .. nr {
				v[r] *= rsafmn
			}
			beta *= rsafmn
			alpha_ *= rsafmn
			if math.abs(beta) >= safmin {
				break
			}
		}
		xnorm = if nr == 2 { math.abs(v[1]) } else { math.hypot(v[1], v[2]) }
		beta = -math.copysign(dlapy2(alpha_, xnorm), alpha_)
	}
	tau := (beta - alpha_) / beta
	sc := 1 / (alpha_ - beta)
	for r in 1 .. nr {
		v[r] *= sc
	}
	for _ in 0 .. knt {
		beta *= safmin
	}
	return beta, tau
}
