module lapack64

import math

// rot_rows applies a sequence of plane rotations (pivot variable) from the
// left to nr consecutive rows of the column-major matrix a, for ncols columns.
// The block starts at offset off. The rotation j acts on rows j and j+1 with
// cosine cs[j] and sine sn[j]. If forward is true the rotations are applied
// for j = 0..nr-2, otherwise for j = nr-2..0 (dlasr with SIDE='L', PIVOT='V').
fn rot_rows(forward bool, nr int, ncols int, mut a []f64, off int, lda int, cs []f64, sn []f64) {
	if nr < 2 || ncols <= 0 {
		return
	}
	if a.len < off + (ncols - 1) * lda + nr || cs.len < nr - 1 || sn.len < nr - 1 {
		panic(short_a)
	}
	unsafe {
		// Four columns are processed together: the rotation chain inside a
		// column is serial, so independent columns hide the latency.
		mut k := 0
		for ; k + 3 < ncols; k += 4 {
			p0 := &a[off + k * lda]
			p1 := &a[off + (k + 1) * lda]
			p2 := &a[off + (k + 2) * lda]
			p3 := &a[off + (k + 3) * lda]
			if forward {
				for j in 0 .. nr - 1 {
					ct := cs[j]
					st := sn[j]
					if ct != 1.0 || st != 0.0 {
						t0 := p0[j + 1]
						p0[j + 1] = ct * t0 - st * p0[j]
						p0[j] = st * t0 + ct * p0[j]
						t1 := p1[j + 1]
						p1[j + 1] = ct * t1 - st * p1[j]
						p1[j] = st * t1 + ct * p1[j]
						t2 := p2[j + 1]
						p2[j + 1] = ct * t2 - st * p2[j]
						p2[j] = st * t2 + ct * p2[j]
						t3 := p3[j + 1]
						p3[j + 1] = ct * t3 - st * p3[j]
						p3[j] = st * t3 + ct * p3[j]
					}
				}
			} else {
				for j := nr - 2; j >= 0; j-- {
					ct := cs[j]
					st := sn[j]
					if ct != 1.0 || st != 0.0 {
						t0 := p0[j + 1]
						p0[j + 1] = ct * t0 - st * p0[j]
						p0[j] = st * t0 + ct * p0[j]
						t1 := p1[j + 1]
						p1[j + 1] = ct * t1 - st * p1[j]
						p1[j] = st * t1 + ct * p1[j]
						t2 := p2[j + 1]
						p2[j + 1] = ct * t2 - st * p2[j]
						p2[j] = st * t2 + ct * p2[j]
						t3 := p3[j + 1]
						p3[j + 1] = ct * t3 - st * p3[j]
						p3[j] = st * t3 + ct * p3[j]
					}
				}
			}
		}
		for ; k < ncols; k++ {
			p0 := &a[off + k * lda]
			if forward {
				for j in 0 .. nr - 1 {
					ct := cs[j]
					st := sn[j]
					if ct != 1.0 || st != 0.0 {
						t0 := p0[j + 1]
						p0[j + 1] = ct * t0 - st * p0[j]
						p0[j] = st * t0 + ct * p0[j]
					}
				}
			} else {
				for j := nr - 2; j >= 0; j-- {
					ct := cs[j]
					st := sn[j]
					if ct != 1.0 || st != 0.0 {
						t0 := p0[j + 1]
						p0[j + 1] = ct * t0 - st * p0[j]
						p0[j] = st * t0 + ct * p0[j]
					}
				}
			}
		}
	}
}

// rot_cols applies a sequence of plane rotations (pivot variable) from the
// right to nc consecutive columns of the column-major matrix a, for nrows
// rows (dlasr with SIDE='R', PIVOT='V').
fn rot_cols(forward bool, nrows int, nc int, mut a []f64, off int, lda int, cs []f64, sn []f64) {
	if nc < 2 || nrows <= 0 {
		return
	}
	if forward {
		for j in 0 .. nc - 1 {
			rot_col_pair(nrows, mut a, off + j * lda, off + (j + 1) * lda, cs[j], sn[j])
		}
	} else {
		for j := nc - 2; j >= 0; j-- {
			rot_col_pair(nrows, mut a, off + j * lda, off + (j + 1) * lda, cs[j], sn[j])
		}
	}
}

fn rot_col_pair(nrows int, mut a []f64, c0 int, c1 int, ct f64, st f64) {
	if ct == 1.0 && st == 0.0 {
		return
	}
	if a.len < c0 + nrows || a.len < c1 + nrows {
		panic(short_a)
	}
	unsafe {
		p0 := &a[c0]
		p1 := &a[c1]
		for i in 0 .. nrows {
			temp := p1[i]
			p1[i] = ct * temp - st * p0[i]
			p0[i] = st * temp + ct * p0[i]
		}
	}
}

// dbdsqr computes the singular values and, optionally, the right and/or left
// singular vectors of a real n×n bidiagonal matrix B using the implicit
// zero-shift QR algorithm. All matrices are column-major.
//
// uplo selects upper_tri or lower_tri bidiagonal. d (length n) holds the
// diagonal and e (length n-1) the off-diagonal elements of B. On exit d holds
// the singular values in decreasing order.
//
// If ncvt > 0, vt (n×ncvt) is overwritten by Pᵀ*VT where B = Q*S*Pᵀ; if
// nru > 0, u (nru×n) is overwritten by U*Q; if ncc > 0, c (n×ncc) is
// overwritten by Qᵀ*C.
//
// The return value is info: 0 on success, otherwise the number of
// off-diagonal elements that did not converge to zero. A negative value -i
// indicates that the i-th argument had an illegal value.
pub fn dbdsqr(uplo MatrixType, n int, ncvt int, nru int, ncc int, mut d []f64, mut e []f64, mut vt []f64, ldvt int, mut u []f64, ldu int, mut c []f64, ldc int) int {
	if uplo != .upper_tri && uplo != .lower_tri {
		return -1
	}
	if n < 0 {
		return -2
	}
	if ncvt < 0 {
		return -3
	}
	if nru < 0 {
		return -4
	}
	if ncc < 0 {
		return -5
	}
	if (ncvt == 0 && ldvt < 1) || (ncvt > 0 && ldvt < math.max(1, n)) {
		return -9
	}
	if ldu < math.max(1, nru) {
		return -11
	}
	if (ncc == 0 && ldc < 1) || (ncc > 0 && ldc < math.max(1, n)) {
		return -13
	}
	if n == 0 {
		return 0
	}
	if d.len < n || e.len < n - 1 {
		return -6
	}
	eps := dlamch_e
	unfl := dlamch_s
	maxitr := 6

	mut cs := []f64{len: n}
	mut sn := []f64{len: n}
	mut cs2 := []f64{len: n}
	mut sn2 := []f64{len: n}

	if n > 1 && ncvt == 0 && nru == 0 && ncc == 0 {
		// No vectors are wanted: the dqds algorithm computes the singular
		// values to high relative accuracy and is faster than implicit QR.
		// If it does not finish, fall through to the QR iteration, which
		// continues from the (still valid) bidiagonal matrix left in d and e.
		mut work := []f64{len: 4 * n}
		if dlasq1(n, mut d, mut e, mut work) == 0 {
			return 0
		}
	}
	if n > 1 {
		if uplo == .lower_tri {
			// Rotate to upper bidiagonal form.
			for i in 0 .. n - 1 {
				cr, sr, r := dlartg(d[i], e[i])
				d[i] = r
				e[i] = sr * d[i + 1]
				d[i + 1] = cr * d[i + 1]
				cs[i] = cr
				sn[i] = sr
			}
			if nru > 0 {
				rot_cols(true, nru, n, mut u, 0, ldu, cs, sn)
			}
			if ncc > 0 {
				rot_rows(true, n, ncc, mut c, 0, ldc, cs, sn)
			}
		}

		// Compute the singular value convergence thresholds.
		tolmul := math.max(10.0, math.min(100.0, math.pow(eps, -0.125)))
		tol := tolmul * eps

		mut smax := 0.0
		for i in 0 .. n {
			smax = math.max(smax, math.abs(d[i]))
		}
		for i in 0 .. n - 1 {
			smax = math.max(smax, math.abs(e[i]))
		}
		mut sminl := 0.0
		mut sminoa := math.abs(d[0])
		if sminoa != 0 {
			mut mu := sminoa
			for i in 1 .. n {
				mu = math.abs(d[i]) * (mu / (mu + math.abs(e[i - 1])))
				sminoa = math.min(sminoa, mu)
				if sminoa == 0 {
					break
				}
			}
		}
		sminoa = sminoa / math.sqrt(f64(n))
		thresh := math.max(tol * sminoa, f64(maxitr) * f64(n) * f64(n) * unfl)

		// Main iteration loop. m and ll are 1-based as in LAPACK.
		maxitdivn := maxitr * n
		mut iterdivn := 0
		mut iter := -1
		mut oldll := -1
		mut oldm := -1
		mut idir := 0
		mut m := n
		main_loop: for {
			if m <= 1 {
				break
			}
			if iter >= n {
				iter -= n
				iterdivn++
				if iterdivn >= maxitdivn {
					// Failure to converge.
					mut cnt := 0
					for i in 0 .. n - 1 {
						if e[i] != 0 {
							cnt++
						}
					}
					return cnt
				}
			}

			// Find diagonal block of matrix to work on.
			smax = math.abs(d[m - 1])
			mut ll := 0
			mut split := false
			for lll in 1 .. m {
				ll = m - lll
				abss := math.abs(d[ll - 1])
				abse := math.abs(e[ll - 1])
				if abse <= thresh {
					e[ll - 1] = 0.0
					split = true
					break
				}
				smax = math.max(smax, math.max(abss, abse))
			}
			if split {
				if ll == m - 1 {
					// Convergence of bottom singular value, return to top.
					m--
					continue main_loop
				}
			} else {
				ll = 0
			}
			ll++
			// e[ll-1] .. e[m-2] are nonzero.

			if ll == m - 1 {
				// 2×2 block, handle separately.
				sigmn, sigmx, sinr, cosr, sinl, cosl := dlasv2(d[m - 2], e[m - 2], d[m - 1])
				d[m - 2] = sigmx
				e[m - 2] = 0.0
				d[m - 1] = sigmn
				if ncvt > 0 {
					// drot on rows m-1 and m of vt.
					for k in 0 .. ncvt {
						i0 := m - 2 + k * ldvt
						t := cosr * vt[i0] + sinr * vt[i0 + 1]
						vt[i0 + 1] = cosr * vt[i0 + 1] - sinr * vt[i0]
						vt[i0] = t
					}
				}
				if nru > 0 {
					// drot on columns m-1 and m of u.
					for i in 0 .. nru {
						i0 := i + (m - 2) * ldu
						i1 := i + (m - 1) * ldu
						t := cosl * u[i0] + sinl * u[i1]
						u[i1] = cosl * u[i1] - sinl * u[i0]
						u[i0] = t
					}
				}
				if ncc > 0 {
					for k in 0 .. ncc {
						i0 := m - 2 + k * ldc
						t := cosl * c[i0] + sinl * c[i0 + 1]
						c[i0 + 1] = cosl * c[i0 + 1] - sinl * c[i0]
						c[i0] = t
					}
				}
				m -= 2
				continue main_loop
			}

			// If working on a new submatrix, choose shift direction (from
			// larger end diagonal element towards smaller).
			if ll > oldm || m < oldll {
				if math.abs(d[ll - 1]) >= math.abs(d[m - 1]) {
					idir = 1
				} else {
					idir = 2
				}
			}

			// Apply convergence tests.
			if idir == 1 {
				// Run convergence test in forward direction. First apply
				// standard test to bottom of matrix.
				if math.abs(e[m - 2]) <= math.abs(tol) * math.abs(d[m - 1]) {
					e[m - 2] = 0.0
					continue main_loop
				}
				mut mu := math.abs(d[ll - 1])
				sminl = mu
				for lll in ll .. m {
					if math.abs(e[lll - 1]) <= tol * mu {
						e[lll - 1] = 0.0
						continue main_loop
					}
					mu = math.abs(d[lll]) * (mu / (mu + math.abs(e[lll - 1])))
					sminl = math.min(sminl, mu)
				}
			} else {
				// Run convergence test in backward direction. First apply
				// standard test to top of matrix.
				if math.abs(e[ll - 1]) <= math.abs(tol) * math.abs(d[ll - 1]) {
					e[ll - 1] = 0.0
					continue main_loop
				}
				mut mu := math.abs(d[m - 1])
				sminl = mu
				for lll := m - 1; lll >= ll; lll-- {
					if math.abs(e[lll - 1]) <= tol * mu {
						e[lll - 1] = 0.0
						continue main_loop
					}
					mu = math.abs(d[lll - 1]) * (mu / (mu + math.abs(e[lll - 1])))
					sminl = math.min(sminl, mu)
				}
			}
			oldll = ll
			oldm = m

			// Compute shift. First, test if shifting would ruin relative
			// accuracy, and if so set the shift to zero.
			mut shift := 0.0
			if f64(n) * tol * (sminl / smax) <= math.max(eps, 0.01 * tol) {
				shift = 0.0
			} else {
				mut sll := 0.0
				mut r := 0.0
				if idir == 1 {
					sll = math.abs(d[ll - 1])
					shift, r = dlas2(d[m - 2], e[m - 2], d[m - 1])
				} else {
					sll = math.abs(d[m - 1])
					shift, r = dlas2(d[ll - 1], e[ll - 1], d[ll])
				}
				// Test if shift negligible, and if so set to zero.
				if sll > 0 {
					q := shift / sll
					if q * q < eps {
						shift = 0.0
					}
				}
			}

			// Increment iteration count.
			iter += m - ll
			nb := m - ll + 1

			if shift == 0 {
				// Simplified QR iteration with zero shift.
				if idir == 1 {
					mut cs_ := 1.0
					mut oldcs := 1.0
					mut oldsn := 0.0
					mut sn_ := 0.0
					mut r := 0.0
					for i in ll .. m {
						cs_, sn_, r = dlartg(d[i - 1] * cs_, e[i - 1])
						if i > ll {
							e[i - 2] = oldsn * r
						}
						oldcs, oldsn, d[i - 1] = dlartg(oldcs * r, d[i] * sn_)
						cs[i - ll] = cs_
						sn[i - ll] = sn_
						cs2[i - ll] = oldcs
						sn2[i - ll] = oldsn
					}
					h := d[m - 1] * cs_
					d[m - 1] = h * oldcs
					e[m - 2] = h * oldsn
					if ncvt > 0 {
						rot_rows(true, nb, ncvt, mut vt, ll - 1, ldvt, cs, sn)
					}
					if nru > 0 {
						rot_cols(true, nru, nb, mut u, (ll - 1) * ldu, ldu, cs2, sn2)
					}
					if ncc > 0 {
						rot_rows(true, nb, ncc, mut c, ll - 1, ldc, cs2, sn2)
					}
				} else {
					mut cs_ := 1.0
					mut oldcs := 1.0
					mut oldsn := 0.0
					mut sn_ := 0.0
					mut r := 0.0
					for i := m; i >= ll + 1; i-- {
						cs_, sn_, r = dlartg(d[i - 1] * cs_, e[i - 2])
						if i < m {
							e[i - 1] = oldsn * r
						}
						oldcs, oldsn, d[i - 1] = dlartg(oldcs * r, d[i - 2] * sn_)
						cs[i - ll - 1] = cs_
						sn[i - ll - 1] = -sn_
						cs2[i - ll - 1] = oldcs
						sn2[i - ll - 1] = -oldsn
					}
					h := d[ll - 1] * cs_
					d[ll - 1] = h * oldcs
					e[ll - 1] = h * oldsn
					if ncvt > 0 {
						rot_rows(false, nb, ncvt, mut vt, ll - 1, ldvt, cs2, sn2)
					}
					if nru > 0 {
						rot_cols(false, nru, nb, mut u, (ll - 1) * ldu, ldu, cs, sn)
					}
					if ncc > 0 {
						rot_rows(false, nb, ncc, mut c, ll - 1, ldc, cs, sn)
					}
				}
			} else {
				// Use nonzero shift.
				if idir == 1 {
					// Chase bulge from top to bottom.
					mut f := (math.abs(d[ll - 1]) - shift) * (math.copysign(1.0, d[ll - 1]) +
						shift / d[ll - 1])
					mut g := e[ll - 1]
					for i in ll .. m {
						cosr, sinr, r := dlartg(f, g)
						if i > ll {
							e[i - 2] = r
						}
						f = cosr * d[i - 1] + sinr * e[i - 1]
						e[i - 1] = cosr * e[i - 1] - sinr * d[i - 1]
						g = sinr * d[i]
						d[i] = cosr * d[i]
						cosl, sinl, r2 := dlartg(f, g)
						d[i - 1] = r2
						f = cosl * e[i - 1] + sinl * d[i]
						d[i] = cosl * d[i] - sinl * e[i - 1]
						if i < m - 1 {
							g = sinl * e[i]
							e[i] = cosl * e[i]
						}
						cs[i - ll] = cosr
						sn[i - ll] = sinr
						cs2[i - ll] = cosl
						sn2[i - ll] = sinl
					}
					e[m - 2] = f
					if ncvt > 0 {
						rot_rows(true, nb, ncvt, mut vt, ll - 1, ldvt, cs, sn)
					}
					if nru > 0 {
						rot_cols(true, nru, nb, mut u, (ll - 1) * ldu, ldu, cs2, sn2)
					}
					if ncc > 0 {
						rot_rows(true, nb, ncc, mut c, ll - 1, ldc, cs2, sn2)
					}
					// Test convergence.
					if math.abs(e[m - 2]) <= thresh {
						e[m - 2] = 0.0
					}
				} else {
					// Chase bulge from bottom to top.
					mut f := (math.abs(d[m - 1]) - shift) * (math.copysign(1.0, d[m - 1]) +
						shift / d[m - 1])
					mut g := e[m - 2]
					for i := m; i >= ll + 1; i-- {
						cosr, sinr, r := dlartg(f, g)
						if i < m {
							e[i - 1] = r
						}
						f = cosr * d[i - 1] + sinr * e[i - 2]
						e[i - 2] = cosr * e[i - 2] - sinr * d[i - 1]
						g = sinr * d[i - 2]
						d[i - 2] = cosr * d[i - 2]
						cosl, sinl, r2 := dlartg(f, g)
						d[i - 1] = r2
						f = cosl * e[i - 2] + sinl * d[i - 2]
						d[i - 2] = cosl * d[i - 2] - sinl * e[i - 2]
						if i > ll + 1 {
							g = sinl * e[i - 3]
							e[i - 3] = cosl * e[i - 3]
						}
						cs[i - ll - 1] = cosr
						sn[i - ll - 1] = -sinr
						cs2[i - ll - 1] = cosl
						sn2[i - ll - 1] = -sinl
					}
					e[ll - 1] = f
					// Test convergence.
					if math.abs(e[ll - 1]) <= thresh {
						e[ll - 1] = 0.0
					}
					if ncvt > 0 {
						rot_rows(false, nb, ncvt, mut vt, ll - 1, ldvt, cs2, sn2)
					}
					if nru > 0 {
						rot_cols(false, nru, nb, mut u, (ll - 1) * ldu, ldu, cs, sn)
					}
					if ncc > 0 {
						rot_rows(false, nb, ncc, mut c, ll - 1, ldc, cs, sn)
					}
				}
			}
		}
	}

	// All singular values converged, so make them positive.
	for i in 0 .. n {
		if d[i] < 0.0 {
			d[i] = -d[i]
			// Change sign of singular vectors, if desired.
			for k in 0 .. ncvt {
				vt[i + k * ldvt] = -vt[i + k * ldvt]
			}
		} else if d[i] == 0.0 {
			d[i] = 0.0 // normalise -0
		}
	}

	// Sort the singular values into decreasing order (insertion sort on
	// singular values, but only one transposition per singular vector).
	for i in 1 .. n {
		// Scan for the smallest d[j] among the first n-i+1 entries.
		mut isub := 0
		mut smin := d[0]
		for j in 1 .. n + 1 - i {
			if d[j] <= smin {
				isub = j
				smin = d[j]
			}
		}
		last := n - i
		if isub != last {
			// Swap singular values and vectors.
			d[isub] = d[last]
			d[last] = smin
			for k in 0 .. ncvt {
				vt[isub + k * ldvt], vt[last + k * ldvt] = vt[last + k * ldvt], vt[isub + k * ldvt]
			}
			for k in 0 .. nru {
				u[k + isub * ldu], u[k + last * ldu] = u[k + last * ldu], u[k + isub * ldu]
			}
			for k in 0 .. ncc {
				c[isub + k * ldc], c[last + k * ldc] = c[last + k * ldc], c[isub + k * ldc]
			}
		}
	}
	return 0
}
