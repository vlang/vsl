module lapack64

import math

// tr_axpy computes y[yo:yo+n] += alpha * x[xo:xo+n].
fn tr_axpy(n int, alpha f64, x []f64, xo int, mut y []f64, yo int) {
	if n <= 0 || alpha == 0 {
		return
	}
	unsafe {
		xp := &x[xo]
		yp := &y[yo]
		for i in 0 .. n {
			yp[i] += alpha * xp[i]
		}
	}
}

// tr_dot returns the dot product of x[xo:xo+n] and y[yo:yo+n].
fn tr_dot(n int, x []f64, xo int, y []f64, yo int) f64 {
	if n <= 0 {
		return 0
	}
	mut s := 0.0
	unsafe {
		xp := &x[xo]
		yp := &y[yo]
		for i in 0 .. n {
			s += xp[i] * yp[i]
		}
	}
	return s
}

// tr_gemv_inplace sets v[:, yc] = beta*v[:, yc] + V[:, c0:c0+nc] * x[xo:xo+nc]
// for the n-row column-major matrix v (leading dimension ld). The columns
// c0:c0+nc and yc must be distinct.
fn tr_gemv_inplace(n int, nc int, mut v []f64, c0 int, ld int, x []f64, xo int, beta f64, yc int) {
	unsafe {
		vp := &v[0]
		yp := &vp[yc * ld]
		if beta != 1 {
			for i in 0 .. n {
				yp[i] *= beta
			}
		}
		for j in 0 .. nc {
			xj := x[xo + j]
			if xj == 0 {
				continue
			}
			cp := &vp[(c0 + j) * ld]
			for i in 0 .. n {
				yp[i] += xj * cp[i]
			}
		}
	}
}

fn tr_col_scale(n int, alpha f64, mut v []f64, col int, ld int) {
	unsafe {
		cp := &v[col * ld]
		for i in 0 .. n {
			cp[i] *= alpha
		}
	}
}

fn tr_col_absmax(n int, v []f64, col int, ld int) f64 {
	mut mx := 0.0
	unsafe {
		cp := &v[col * ld]
		for i in 0 .. n {
			a := math.abs(cp[i])
			if a > mx {
				mx = a
			}
		}
	}
	return mx
}

fn tr_pair_absmax(n int, v []f64, col int, ld int) f64 {
	mut mx := 0.0
	unsafe {
		c0 := &v[col * ld]
		c1 := &v[(col + 1) * ld]
		for i in 0 .. n {
			a := math.abs(c0[i]) + math.abs(c1[i])
			if a > mx {
				mx = a
			}
		}
	}
	return mx
}

// dtrevc3 computes some or all of the right and/or left eigenvectors of a
// real upper quasi-triangular n×n column-major matrix T (the Schur form
// returned by dhseqr). Matrices of this type are produced by the Schur
// factorization of a real general matrix, A = Q*T*Qᵀ.
//
// The right eigenvector x and the left eigenvector y of T corresponding to an
// eigenvalue w are defined by T*x = w*x and yᴴ*T = w*yᴴ. The routine
// computes the eigenvectors by back substitution; the 2×2 diagonal blocks of
// T give complex conjugate eigenvalue pairs, whose eigenvectors are stored as
// two consecutive real columns holding the real and imaginary parts of the
// vector for the eigenvalue with positive imaginary part (the vector for the
// conjugate eigenvalue is its complex conjugate).
//
// side selects right (ev_right), left (ev_left) or both sets of eigenvectors.
// howmny selects all eigenvectors (ev_all), all eigenvectors back-transformed
// by the matrices in vr/vl (ev_all_mul_q, for which vr and/or vl must contain
// the Schur vectors Q on entry so that A's eigenvectors Q*x are returned), or
// the eigenvectors selected by select (ev_selected: a real eigenvector is
// selected with select[j]; a complex pair with select[j] or select[j+1]; on
// exit select is modified so that select[j] is true and select[j+1] false
// for a selected pair). mm is the number of columns available in vl and vr.
//
// Each eigenvector is scaled so that the element of largest magnitude has
// magnitude 1 (|re| + |im| for complex vectors). dtrevc3 returns the number
// of columns used (m) and info: 0 on success, -i if the i-th argument was
// illegal.
//
// This is the non-blocked back-substitution of LAPACK DTREVC (BSD-3-Clause,
// University of Tennessee et al.) with DLALN2 to solve the small shifted
// systems with overflow control.
pub fn dtrevc3(side EigenVectorsSide, howmny EigenVectorsHowMany, mut select []bool, n int, t []f64, ldt int, mut vl []f64, ldvl int, mut vr []f64, ldvr int, mm int) (int, int) {
	bothv := side == .ev_both
	rightv := side == .ev_right || bothv
	leftv := side == .ev_left || bothv
	over := howmny == .ev_all_mul_q
	somev := howmny == .ev_selected
	if !rightv && !leftv {
		return 0, -1
	}
	if howmny != .ev_all && howmny != .ev_all_mul_q && howmny != .ev_selected {
		return 0, -2
	}
	if n < 0 {
		return 0, -4
	}
	if ldt < math.max(1, n) {
		return 0, -6
	}
	if ldvl < 1 || (leftv && ldvl < n) {
		return 0, -8
	}
	if ldvr < 1 || (rightv && ldvr < n) {
		return 0, -10
	}
	// Set m to the number of columns required to store the selected
	// eigenvectors, standardize the array select if necessary.
	mut m := 0
	if somev {
		mut pair := false
		for j in 0 .. n {
			if pair {
				pair = false
				select[j] = false
			} else if j < n - 1 {
				if t[j + 1 + j * ldt] == 0 {
					if select[j] {
						m++
					}
				} else {
					pair = true
					if select[j] || select[j + 1] {
						select[j] = true
						m += 2
					}
				}
			} else if select[n - 1] {
				m++
			}
		}
	} else {
		m = n
	}
	if mm < m {
		return 0, -11
	}
	if n == 0 {
		return 0, 0
	}
	// Set the constants to control overflow.
	unfl := dlamch_s
	ulp := dlamch_p
	smlnum := unfl * (f64(n) / ulp)
	bignum := (1.0 - ulp) / smlnum
	// Store the 1-norm of each column of the strictly upper triangular part
	// of T in work[0:n] to control overflow in the triangular solver; work[n:2n]
	// and work[2n:3n] hold the real and imaginary parts of the vector.
	n2 := 2 * n
	mut work := []f64{len: 3 * n}
	for j in 1 .. n {
		mut s := 0.0
		for i in 0 .. j {
			s += math.abs(t[i + j * ldt])
		}
		work[j] = s
	}
	if rightv {
		// Compute right eigenvectors. ip is 0 for a real eigenvalue, -1 for
		// the second and +1 for the first of a complex pair (processing goes
		// from the bottom up).
		mut ip := 0
		mut ic := m - 1
		for ki := n - 1; ki >= 0; ki-- {
			if ip == 1 {
				ip = 0
				continue
			}
			if ki > 0 && t[ki + (ki - 1) * ldt] != 0 {
				ip = -1
			}
			mut selected := true
			if somev {
				if ip == 0 {
					selected = select[ki]
				} else {
					selected = select[ki - 1]
				}
			}
			if selected {
				// Compute the ki-th eigenvalue (wr, wi).
				wr := t[ki + ki * ldt]
				mut wi := 0.0
				if ip != 0 {
					wi = math.sqrt(math.abs(t[ki + (ki - 1) * ldt])) * math.sqrt(math.abs(t[ki - 1 + ki * ldt]))
				}
				smin := math.max(ulp * (math.abs(wr) + math.abs(wi)), smlnum)
				if ip == 0 {
					// Real right eigenvector.
					work[ki + n] = 1
					// Form right-hand side.
					for k in 0 .. ki {
						work[k + n] = -t[k + ki * ldt]
					}
					// Solve the upper quasi-triangular system:
					// (T[0:ki,0:ki] - wr)*x = scale*work.
					mut jnxt := ki - 1
					for j := ki - 1; j >= 0; j-- {
						if j > jnxt {
							continue
						}
						mut j1 := j
						j2 := j
						jnxt = j - 1
						if j > 0 {
							if t[j + (j - 1) * ldt] != 0 {
								j1 = j - 1
								jnxt = j - 2
							}
						}
						if j1 == j2 {
							// 1×1 diagonal block.
							mut x, mut scale, xnorm, _ := dlaln2(false, 1, 1, smin, 1.0,
								t, j + j * ldt, ldt, 1.0, 1.0, work, j + n, n, wr, 0.0)
							// Scale x[0][0] to avoid overflow when updating the right-hand side.
							if xnorm > 1 {
								if work[j] > bignum / xnorm {
									x[0][0] /= xnorm
									scale /= xnorm
								}
							}
							if scale != 1 {
								scal_off(ki + 1, scale, mut work, n)
							}
							work[j + n] = x[0][0]
							// Update right-hand side.
							tr_axpy(j, -x[0][0], t, j * ldt, mut work, n)
						} else {
							// 2×2 diagonal block.
							mut x, mut scale, xnorm, _ := dlaln2(false, 2, 1, smin, 1.0,
								t, j - 1 + (j - 1) * ldt, ldt, 1.0, 1.0, work, j - 1 + n,
								n, wr, 0.0)
							if xnorm > 1 {
								beta := math.max(work[j - 1], work[j])
								if beta > bignum / xnorm {
									x[0][0] /= xnorm
									x[1][0] /= xnorm
									scale /= xnorm
								}
							}
							if scale != 1 {
								scal_off(ki + 1, scale, mut work, n)
							}
							work[j - 1 + n] = x[0][0]
							work[j + n] = x[1][0]
							tr_axpy(j - 1, -x[0][0], t, (j - 1) * ldt, mut work, n)
							tr_axpy(j - 1, -x[1][0], t, j * ldt, mut work, n)
						}
					}
					// Copy the vector x or Q*x to VR and normalize.
					if !over {
						for k in 0 .. ki + 1 {
							vr[k + ic * ldvr] = work[k + n]
						}
						mut mx := 0.0
						for k in 0 .. ki + 1 {
							mx = math.max(mx, math.abs(vr[k + ic * ldvr]))
						}
						remax := 1.0 / mx
						scal_off(ki + 1, remax, mut vr, ic * ldvr)
						for k in ki + 1 .. n {
							vr[k + ic * ldvr] = 0
						}
					} else {
						if ki > 0 {
							tr_gemv_inplace(n, ki, mut vr, 0, ldvr, work, n, work[ki + n],
								ki)
						}
						remax := 1.0 / tr_col_absmax(n, vr, ki, ldvr)
						tr_col_scale(n, remax, mut vr, ki, ldvr)
					}
				} else {
					// Complex right eigenvector. Initial solve
					// [ (T[ki-1,ki-1] T[ki-1,ki]) - (wr + i*wi) ] * x = 0.
					// [ (T[ki,ki-1]   T[ki,ki]  )               ]
					if math.abs(t[ki - 1 + ki * ldt]) >= math.abs(t[ki + (ki - 1) * ldt]) {
						work[ki - 1 + n] = 1
						work[ki + n2] = wi / t[ki - 1 + ki * ldt]
					} else {
						work[ki - 1 + n] = -wi / t[ki + (ki - 1) * ldt]
						work[ki + n2] = 1
					}
					work[ki + n] = 0
					work[ki - 1 + n2] = 0
					// Form right-hand side.
					for k in 0 .. ki - 1 {
						work[k + n] = -work[ki - 1 + n] * t[k + (ki - 1) * ldt]
						work[k + n2] = -work[ki + n2] * t[k + ki * ldt]
					}
					// Solve upper quasi-triangular system:
					// (T[0:ki-1,0:ki-1] - (wr+i*wi))*x = scale*(work+i*work2).
					mut jnxt := ki - 2
					for j := ki - 2; j >= 0; j-- {
						if j > jnxt {
							continue
						}
						mut j1 := j
						j2 := j
						jnxt = j - 1
						if j > 0 {
							if t[j + (j - 1) * ldt] != 0 {
								j1 = j - 1
								jnxt = j - 2
							}
						}
						if j1 == j2 {
							// 1×1 diagonal block.
							mut x, mut scale, xnorm, _ := dlaln2(false, 1, 2, smin, 1.0,
								t, j + j * ldt, ldt, 1.0, 1.0, work, j + n, n, wr, wi)
							if xnorm > 1 {
								if work[j] > bignum / xnorm {
									x[0][0] /= xnorm
									x[0][1] /= xnorm
									scale /= xnorm
								}
							}
							if scale != 1 {
								scal_off(ki + 1, scale, mut work, n)
								scal_off(ki + 1, scale, mut work, n2)
							}
							work[j + n] = x[0][0]
							work[j + n2] = x[0][1]
							tr_axpy(j, -x[0][0], t, j * ldt, mut work, n)
							tr_axpy(j, -x[0][1], t, j * ldt, mut work, n2)
						} else {
							// 2×2 diagonal block.
							mut x, mut scale, xnorm, _ := dlaln2(false, 2, 2, smin, 1.0,
								t, j - 1 + (j - 1) * ldt, ldt, 1.0, 1.0, work, j - 1 + n,
								n, wr, wi)
							if xnorm > 1 {
								beta := math.max(work[j - 1], work[j])
								if beta > bignum / xnorm {
									rec := 1.0 / xnorm
									x[0][0] *= rec
									x[0][1] *= rec
									x[1][0] *= rec
									x[1][1] *= rec
									scale *= rec
								}
							}
							if scale != 1 {
								scal_off(ki + 1, scale, mut work, n)
								scal_off(ki + 1, scale, mut work, n2)
							}
							work[j - 1 + n] = x[0][0]
							work[j + n] = x[1][0]
							work[j - 1 + n2] = x[0][1]
							work[j + n2] = x[1][1]
							tr_axpy(j - 1, -x[0][0], t, (j - 1) * ldt, mut work, n)
							tr_axpy(j - 1, -x[1][0], t, j * ldt, mut work, n)
							tr_axpy(j - 1, -x[0][1], t, (j - 1) * ldt, mut work, n2)
							tr_axpy(j - 1, -x[1][1], t, j * ldt, mut work, n2)
						}
					}
					// Copy the vector x or Q*x to VR and normalize.
					if !over {
						for k in 0 .. ki + 1 {
							vr[k + (ic - 1) * ldvr] = work[k + n]
							vr[k + ic * ldvr] = work[k + n2]
						}
						mut emax := 0.0
						for k in 0 .. ki + 1 {
							emax = math.max(emax, math.abs(vr[k + (ic - 1) * ldvr]) +
								math.abs(vr[k + ic * ldvr]))
						}
						remax := 1.0 / emax
						scal_off(ki + 1, remax, mut vr, (ic - 1) * ldvr)
						scal_off(ki + 1, remax, mut vr, ic * ldvr)
						for k in ki + 1 .. n {
							vr[k + (ic - 1) * ldvr] = 0
							vr[k + ic * ldvr] = 0
						}
					} else {
						if ki > 1 {
							tr_gemv_inplace(n, ki - 1, mut vr, 0, ldvr, work, n, work[ki - 1 + n],
								ki - 1)
							tr_gemv_inplace(n, ki - 1, mut vr, 0, ldvr, work, n2, work[ki + n2],
								ki)
						} else {
							tr_col_scale(n, work[ki - 1 + n], mut vr, ki - 1, ldvr)
							tr_col_scale(n, work[ki + n2], mut vr, ki, ldvr)
						}
						remax := 1.0 / tr_pair_absmax(n, vr, ki - 1, ldvr)
						tr_col_scale(n, remax, mut vr, ki - 1, ldvr)
						tr_col_scale(n, remax, mut vr, ki, ldvr)
					}
				}
				ic--
				if ip != 0 {
					ic--
				}
			}
			if ip == -1 {
				ip = 1
			}
		}
	}
	if leftv {
		// Compute left eigenvectors.
		mut ip := 0
		mut ic := 0
		for ki in 0 .. n {
			if ip == -1 {
				ip = 0
				continue
			}
			if ki < n - 1 && t[ki + 1 + ki * ldt] != 0 {
				ip = 1
			}
			mut selected := true
			if somev {
				selected = select[ki]
			}
			if selected {
				// Compute the ki-th eigenvalue (wr, wi).
				wr := t[ki + ki * ldt]
				mut wi := 0.0
				if ip != 0 {
					wi = math.sqrt(math.abs(t[ki + (ki + 1) * ldt])) * math.sqrt(math.abs(t[ki + 1 + ki * ldt]))
				}
				smin := math.max(ulp * (math.abs(wr) + math.abs(wi)), smlnum)
				if ip == 0 {
					// Real left eigenvector.
					work[ki + n] = 1
					// Form right-hand side.
					for k in ki + 1 .. n {
						work[k + n] = -t[ki + k * ldt]
					}
					// Solve the quasi-triangular system:
					// (T[ki+1:n,ki+1:n] - wr)ᵀ*x = scale*work.
					mut vmax := 1.0
					mut vcrit := bignum
					mut jnxt := ki + 1
					for j in ki + 1 .. n {
						if j < jnxt {
							continue
						}
						j1 := j
						mut j2 := j
						jnxt = j + 1
						if j < n - 1 {
							if t[j + 1 + j * ldt] != 0 {
								j2 = j + 1
								jnxt = j + 2
							}
						}
						if j1 == j2 {
							// 1×1 diagonal block. Scale if necessary to avoid
							// overflow when forming the right-hand side.
							if work[j] > vcrit {
								rec := 1.0 / vmax
								scal_off(n - ki, rec, mut work, ki + n)
								vmax = 1
								vcrit = bignum
							}
							work[j + n] -= tr_dot(j - ki - 1, t, ki + 1 + j * ldt, work, ki + 1 + n)
							// Solve (T[j,j] - wr)ᵀ*x = work.
							x, scale, _, _ := dlaln2(false, 1, 1, smin, 1.0, t, j + j * ldt,
								ldt, 1.0, 1.0, work, j + n, n, wr, 0.0)
							if scale != 1 {
								scal_off(n - ki, scale, mut work, ki + n)
							}
							work[j + n] = x[0][0]
							vmax = math.max(math.abs(work[j + n]), vmax)
							vcrit = bignum / vmax
						} else {
							// 2×2 diagonal block.
							beta := math.max(work[j], work[j + 1])
							if beta > vcrit {
								rec := 1.0 / vmax
								scal_off(n - ki, rec, mut work, ki + n)
								vmax = 1
								vcrit = bignum
							}
							work[j + n] -= tr_dot(j - ki - 1, t, ki + 1 + j * ldt, work, ki + 1 + n)
							work[j + 1 + n] -= tr_dot(j - ki - 1, t, ki + 1 + (j + 1) * ldt,
								work, ki + 1 + n)
							// Solve
							// [ T[j,j]-wr   T[j,j+1]      ]ᵀ * x = scale*( work1 )
							// [ T[j+1,j]    T[j+1,j+1]-wr ]               ( work2 )
							x, scale, _, _ := dlaln2(true, 2, 1, smin, 1.0, t, j + j * ldt,
								ldt, 1.0, 1.0, work, j + n, n, wr, 0.0)
							if scale != 1 {
								scal_off(n - ki, scale, mut work, ki + n)
							}
							work[j + n] = x[0][0]
							work[j + 1 + n] = x[1][0]
							vmax = math.max(math.abs(work[j + n]), math.max(math.abs(work[j + 1 + n]), vmax))
							vcrit = bignum / vmax
						}
					}
					// Copy the vector x or Q*x to VL and normalize.
					if !over {
						for k in ki .. n {
							vl[k + ic * ldvl] = work[k + n]
						}
						mut mx := 0.0
						for k in ki .. n {
							mx = math.max(mx, math.abs(vl[k + ic * ldvl]))
						}
						remax := 1.0 / mx
						scal_off(n - ki, remax, mut vl, ki + ic * ldvl)
						for k in 0 .. ki {
							vl[k + ic * ldvl] = 0
						}
					} else {
						if ki < n - 1 {
							tr_gemv_inplace(n, n - ki - 1, mut vl, ki + 1, ldvl, work,
								ki + 1 + n, work[ki + n], ki)
						}
						remax := 1.0 / tr_col_absmax(n, vl, ki, ldvl)
						tr_col_scale(n, remax, mut vl, ki, ldvl)
					}
				} else {
					// Complex left eigenvector. Initial solve:
					// [ (T[ki,ki] T[ki,ki+1])ᵀ - (wr - i*wi) ] * x = 0.
					// [ (T[ki+1,ki] T[ki+1,ki+1])            ]
					if math.abs(t[ki + (ki + 1) * ldt]) >= math.abs(t[ki + 1 + ki * ldt]) {
						work[ki + n] = wi / t[ki + (ki + 1) * ldt]
						work[ki + 1 + n2] = 1
					} else {
						work[ki + n] = 1
						work[ki + 1 + n2] = -wi / t[ki + 1 + ki * ldt]
					}
					work[ki + 1 + n] = 0
					work[ki + n2] = 0
					// Form right-hand side.
					for k in ki + 2 .. n {
						work[k + n] = -work[ki + n] * t[ki + k * ldt]
						work[k + n2] = -work[ki + 1 + n2] * t[ki + 1 + k * ldt]
					}
					// Solve the complex quasi-triangular system:
					// (T[ki+2:n,ki+2:n] - (wr-i*wi))ᵀ*x = work1+i*work2.
					mut vmax := 1.0
					mut vcrit := bignum
					mut jnxt := ki + 2
					for j in ki + 2 .. n {
						if j < jnxt {
							continue
						}
						j1 := j
						mut j2 := j
						jnxt = j + 1
						if j < n - 1 {
							if t[j + 1 + j * ldt] != 0 {
								j2 = j + 1
								jnxt = j + 2
							}
						}
						if j1 == j2 {
							// 1×1 diagonal block.
							if work[j] > vcrit {
								rec := 1.0 / vmax
								scal_off(n - ki, rec, mut work, ki + n)
								scal_off(n - ki, rec, mut work, ki + n2)
								vmax = 1
								vcrit = bignum
							}
							work[j + n] -= tr_dot(j - ki - 2, t, ki + 2 + j * ldt, work, ki + 2 + n)
							work[j + n2] -= tr_dot(j - ki - 2, t, ki + 2 + j * ldt, work,
								ki + 2 + n2)
							// Solve (T[j,j] - (wr-i*wi))*(x11+i*x12) = wk+i*wk2.
							x, scale, _, _ := dlaln2(false, 1, 2, smin, 1.0, t, j + j * ldt,
								ldt, 1.0, 1.0, work, j + n, n, wr, -wi)
							if scale != 1 {
								scal_off(n - ki, scale, mut work, ki + n)
								scal_off(n - ki, scale, mut work, ki + n2)
							}
							work[j + n] = x[0][0]
							work[j + n2] = x[0][1]
							vmax = math.max(math.abs(work[j + n]), math.max(math.abs(work[j + n2]), vmax))
							vcrit = bignum / vmax
						} else {
							// 2×2 diagonal block.
							beta := math.max(work[j], work[j + 1])
							if beta > vcrit {
								rec := 1.0 / vmax
								scal_off(n - ki, rec, mut work, ki + n)
								scal_off(n - ki, rec, mut work, ki + n2)
								vmax = 1
								vcrit = bignum
							}
							work[j + n] -= tr_dot(j - ki - 2, t, ki + 2 + j * ldt, work, ki + 2 + n)
							work[j + n2] -= tr_dot(j - ki - 2, t, ki + 2 + j * ldt, work,
								ki + 2 + n2)
							work[j + 1 + n] -= tr_dot(j - ki - 2, t, ki + 2 + (j + 1) * ldt,
								work, ki + 2 + n)
							work[j + 1 + n2] -= tr_dot(j - ki - 2, t, ki + 2 + (j + 1) * ldt,
								work, ki + 2 + n2)
							// Solve 2×2 complex linear equation
							// ([T[j,j] T[j,j+1]; T[j+1,j] T[j+1,j+1]]ᵀ - (wr-i*wi)*I)*x = scale*b.
							x, scale, _, _ := dlaln2(true, 2, 2, smin, 1.0, t, j + j * ldt,
								ldt, 1.0, 1.0, work, j + n, n, wr, -wi)
							if scale != 1 {
								scal_off(n - ki, scale, mut work, ki + n)
								scal_off(n - ki, scale, mut work, ki + n2)
							}
							work[j + n] = x[0][0]
							work[j + n2] = x[0][1]
							work[j + 1 + n] = x[1][0]
							work[j + 1 + n2] = x[1][1]
							vmax = math.max(math.max(math.abs(x[0][0]), math.abs(x[0][1])),
								math.max(math.abs(x[1][0]), math.max(math.abs(x[1][1]), vmax)))
							vcrit = bignum / vmax
						}
					}
					// Copy the vector x or Q*x to VL and normalize.
					if !over {
						for k in ki .. n {
							vl[k + ic * ldvl] = work[k + n]
							vl[k + (ic + 1) * ldvl] = work[k + n2]
						}
						mut emax := 0.0
						for k in ki .. n {
							emax = math.max(emax, math.abs(vl[k + ic * ldvl]) +
								math.abs(vl[k + (ic + 1) * ldvl]))
						}
						remax := 1.0 / emax
						scal_off(n - ki, remax, mut vl, ki + ic * ldvl)
						scal_off(n - ki, remax, mut vl, ki + (ic + 1) * ldvl)
						for k in 0 .. ki {
							vl[k + ic * ldvl] = 0
							vl[k + (ic + 1) * ldvl] = 0
						}
					} else {
						if ki < n - 2 {
							tr_gemv_inplace(n, n - ki - 2, mut vl, ki + 2, ldvl, work,
								ki + 2 + n, work[ki + n], ki)
							tr_gemv_inplace(n, n - ki - 2, mut vl, ki + 2, ldvl, work,
								ki + 2 + n2, work[ki + 1 + n2], ki + 1)
						} else {
							tr_col_scale(n, work[ki + n], mut vl, ki, ldvl)
							tr_col_scale(n, work[ki + 1 + n2], mut vl, ki + 1, ldvl)
						}
						remax := 1.0 / tr_pair_absmax(n, vl, ki, ldvl)
						tr_col_scale(n, remax, mut vl, ki, ldvl)
						tr_col_scale(n, remax, mut vl, ki + 1, ldvl)
					}
				}
				ic++
				if ip != 0 {
					ic++
				}
			}
			if ip == 1 {
				ip = -1
			}
		}
	}
	return m, 0
}
