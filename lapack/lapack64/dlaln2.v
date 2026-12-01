module lapack64

import math

// dladiv_cm performs the robust complex division (a + i*b) / (c + i*d) and
// returns the real and imaginary parts of the quotient (Smith's algorithm,
// which avoids spurious overflow and underflow in the intermediate results).
fn dladiv_cm(a f64, b f64, c f64, d f64) (f64, f64) {
	if math.abs(d) < math.abs(c) {
		e := d / c
		f := c + d * e
		return (a + b * e) / f, (b - a * e) / f
	}
	e := c / d
	f := d + c * e
	return (b + a * e) / f, (-a + b * e) / f
}

// dlaln2 solves a system of the form (ca*A - w*D)*X = s*B or
// (ca*Aᵀ - w*D)*X = s*B with possible scaling s and perturbation of A, where
// A is a na×na real matrix (na = 1 or 2), D = diag(d1, d2), w = wr + i*wi is
// a real (nw = 1) or complex (nw = 2) scalar, and B and X are na×nw matrices.
// The scale factor s <= 1 is chosen so that X can be computed without
// overflow; A is perturbed to avoid singularity when its pivots are smaller
// than smin.
//
// a is an na×na column-major block at offset ao with leading dimension lda; b
// is the na×nw block at offset bo with leading dimension ldb. It returns the
// solution as x[2][2] (x[i][j] = X(i,j)), the scale s, the infinity norm of X,
// and info (1 if a perturbation was needed, 0 otherwise).
//
// This is LAPACK DLALN2 (BSD-3-Clause, University of Tennessee et al.) with a
// Smith complex division in place of DLADIV.
pub fn dlaln2(ltrans bool, na int, nw int, smin f64, ca f64, a []f64, ao int, lda int, d1 f64, d2 f64, b []f64, bo int, ldb int, wr f64, wi f64) ([2][2]f64, f64, f64, int) {
	mut x := [2][2]f64{}
	mut scale := 1.0
	mut info := 0
	smlnum := 2.0 * dlamch_s
	bignum := 1.0 / smlnum
	smini := math.max(smin, smlnum)
	if na == 1 {
		// 1×1 (i.e., scalar) system C*X = B.
		if nw == 1 {
			mut csr := ca * a[ao] - wr * d1
			mut cnorm := math.abs(csr)
			// If |C| < smini, use C = smini.
			if cnorm < smini {
				csr = smini
				cnorm = smini
				info = 1
			}
			// Check scaling for X = B / C.
			bnorm := math.abs(b[bo])
			if cnorm < 1 && bnorm > 1 {
				if bnorm > bignum * cnorm {
					scale = 1 / bnorm
				}
			}
			x[0][0] = (b[bo] * scale) / csr
			return x, scale, math.abs(x[0][0]), info
		}
		// Complex 1×1 system (w is complex).
		mut csr := ca * a[ao] - wr * d1
		mut csi := -wi * d1
		mut cnorm := math.abs(csr) + math.abs(csi)
		if cnorm < smini {
			csr = smini
			csi = 0
			cnorm = smini
			info = 1
		}
		bnorm := math.abs(b[bo]) + math.abs(b[bo + ldb])
		if cnorm < 1 && bnorm > 1 {
			if bnorm > bignum * cnorm {
				scale = 1 / bnorm
			}
		}
		xr, xi := dladiv_cm(scale * b[bo], scale * b[bo + ldb], csr, csi)
		x[0][0] = xr
		x[0][1] = xi
		return x, scale, math.abs(xr) + math.abs(xi), info
	}
	// 2×2 system. Compute the real part of C = ca*A - w*D (or ca*Aᵀ - w*D).
	// crv holds C in column-major order: crv[0]=C11, crv[1]=C21, crv[2]=C12, crv[3]=C22.
	mut crv := [4]f64{}
	crv[0] = ca * a[ao] - wr * d1
	crv[3] = ca * a[ao + 1 + lda] - wr * d2
	if ltrans {
		crv[2] = ca * a[ao + 1]
		crv[1] = ca * a[ao + lda]
	} else {
		crv[1] = ca * a[ao + 1]
		crv[2] = ca * a[ao + lda]
	}
	ipivot := [[0, 1, 2, 3], [1, 0, 3, 2], [2, 3, 0, 1], [3, 2, 1, 0]]
	zswap := [false, false, true, true]
	rswap := [false, true, false, true]
	if nw == 1 {
		// Real 2×2 system (w is real). Find the largest element in C.
		mut cmax := 0.0
		mut icmax := -1
		for j in 0 .. 4 {
			if math.abs(crv[j]) > cmax {
				cmax = math.abs(crv[j])
				icmax = j
			}
		}
		// If norm(C) < smini, use smini*identity.
		if cmax < smini {
			bnorm := math.max(math.abs(b[bo]), math.abs(b[bo + 1]))
			if smini < 1 && bnorm > 1 {
				if bnorm > bignum * smini {
					scale = 1 / bnorm
				}
			}
			temp := scale / smini
			x[0][0] = temp * b[bo]
			x[1][0] = temp * b[bo + 1]
			return x, scale, temp * bnorm, 1
		}
		// Gaussian elimination with complete pivoting.
		ur11 := crv[icmax]
		cr21 := crv[ipivot[icmax][1]]
		ur12 := crv[ipivot[icmax][2]]
		cr22 := crv[ipivot[icmax][3]]
		ur11r := 1 / ur11
		lr21 := ur11r * cr21
		mut ur22 := cr22 - ur12 * lr21
		// If smaller pivot < smini, use smini.
		if math.abs(ur22) < smini {
			ur22 = smini
			info = 1
		}
		mut br1 := 0.0
		mut br2 := 0.0
		if rswap[icmax] {
			br1 = b[bo + 1]
			br2 = b[bo]
		} else {
			br1 = b[bo]
			br2 = b[bo + 1]
		}
		br2 -= lr21 * br1
		bbnd := math.max(math.abs(br1 * (ur22 * ur11r)), math.abs(br2))
		if bbnd > 1 && math.abs(ur22) < 1 {
			if bbnd >= bignum * math.abs(ur22) {
				scale = 1 / bbnd
			}
		}
		xr2 := (br2 * scale) / ur22
		xr1 := (scale * br1) * ur11r - xr2 * (ur11r * ur12)
		if zswap[icmax] {
			x[0][0] = xr2
			x[1][0] = xr1
		} else {
			x[0][0] = xr1
			x[1][0] = xr2
		}
		mut xnorm := math.max(math.abs(xr1), math.abs(xr2))
		// Further scaling if norm(A)*norm(X) > overflow.
		if xnorm > 1 && cmax > 1 {
			if xnorm > bignum / cmax {
				temp := cmax / bignum
				x[0][0] *= temp
				x[1][0] *= temp
				xnorm *= temp
				scale *= temp
			}
		}
		return x, scale, xnorm, info
	}
	// Complex 2×2 system (w is complex). Find the largest element in C.
	mut civ := [4]f64{}
	civ[0] = -wi * d1
	civ[1] = 0
	civ[2] = 0
	civ[3] = -wi * d2
	mut cmax := 0.0
	mut icmax := -1
	for j in 0 .. 4 {
		if math.abs(crv[j]) + math.abs(civ[j]) > cmax {
			cmax = math.abs(crv[j]) + math.abs(civ[j])
			icmax = j
		}
	}
	// If norm(C) < smini, use smini*identity.
	if cmax < smini {
		bnorm := math.max(math.abs(b[bo]) + math.abs(b[bo + ldb]), math.abs(b[bo + 1]) +
			math.abs(b[bo + 1 + ldb]))
		if smini < 1 && bnorm > 1 {
			if bnorm > bignum * smini {
				scale = 1 / bnorm
			}
		}
		temp := scale / smini
		x[0][0] = temp * b[bo]
		x[1][0] = temp * b[bo + 1]
		x[0][1] = temp * b[bo + ldb]
		x[1][1] = temp * b[bo + 1 + ldb]
		return x, scale, temp * bnorm, 1
	}
	ur11 := crv[icmax]
	ui11 := civ[icmax]
	cr21 := crv[ipivot[icmax][1]]
	ci21 := civ[ipivot[icmax][1]]
	ur12 := crv[ipivot[icmax][2]]
	ui12 := civ[ipivot[icmax][2]]
	cr22 := crv[ipivot[icmax][3]]
	ci22 := civ[ipivot[icmax][3]]
	mut ur11r := 0.0
	mut ui11r := 0.0
	mut lr21 := 0.0
	mut li21 := 0.0
	mut ur12s := 0.0
	mut ui12s := 0.0
	mut ur22 := 0.0
	mut ui22 := 0.0
	if icmax == 0 || icmax == 3 {
		// Off-diagonals of pivoted C are real.
		if math.abs(ur11) > math.abs(ui11) {
			temp := ui11 / ur11
			ur11r = 1 / (ur11 * (1 + temp * temp))
			ui11r = -temp * ur11r
		} else {
			temp := ur11 / ui11
			ui11r = -1 / (ui11 * (1 + temp * temp))
			ur11r = -temp * ui11r
		}
		lr21 = cr21 * ur11r
		li21 = cr21 * ui11r
		ur12s = ur12 * ur11r
		ui12s = ur12 * ui11r
		ur22 = cr22 - ur12 * lr21
		ui22 = ci22 - ur12 * li21
	} else {
		// Diagonals of pivoted C are real.
		ur11r = 1 / ur11
		ui11r = 0
		lr21 = cr21 * ur11r
		li21 = ci21 * ur11r
		ur12s = ur12 * ur11r
		ui12s = ui12 * ur11r
		ur22 = cr22 - ur12 * lr21 + ui12 * li21
		ui22 = -ur12 * li21 - ui12 * lr21
	}
	mut u22abs := math.abs(ur22) + math.abs(ui22)
	// If smaller pivot < smini, use smini.
	if u22abs < smini {
		ur22 = smini
		ui22 = 0
		info = 1
		u22abs = smini
	}
	mut br1 := 0.0
	mut br2 := 0.0
	mut bi1 := 0.0
	mut bi2 := 0.0
	if rswap[icmax] {
		br2 = b[bo]
		br1 = b[bo + 1]
		bi2 = b[bo + ldb]
		bi1 = b[bo + 1 + ldb]
	} else {
		br1 = b[bo]
		br2 = b[bo + 1]
		bi1 = b[bo + ldb]
		bi2 = b[bo + 1 + ldb]
	}
	br2 = br2 - lr21 * br1 + li21 * bi1
	bi2 = bi2 - li21 * br1 - lr21 * bi1
	bbnd := math.max((math.abs(br1) + math.abs(bi1)) * (u22abs * (math.abs(ur11r) +
		math.abs(ui11r))), math.abs(br2) + math.abs(bi2))
	if bbnd > 1 && u22abs < 1 {
		if bbnd >= bignum * u22abs {
			scale = 1 / bbnd
			br1 *= scale
			bi1 *= scale
			br2 *= scale
			bi2 *= scale
		}
	}
	xr2, xi2 := dladiv_cm(br2, bi2, ur22, ui22)
	xr1 := ur11r * br1 - ui11r * bi1 - ur12s * xr2 + ui12s * xi2
	xi1 := ui11r * br1 + ur11r * bi1 - ui12s * xr2 - ur12s * xi2
	if zswap[icmax] {
		x[0][0] = xr2
		x[1][0] = xr1
		x[0][1] = xi2
		x[1][1] = xi1
	} else {
		x[0][0] = xr1
		x[1][0] = xr2
		x[0][1] = xi1
		x[1][1] = xi2
	}
	mut xnorm := math.max(math.abs(xr1) + math.abs(xi1), math.abs(xr2) + math.abs(xi2))
	// Further scaling if norm(A)*norm(X) > overflow.
	if xnorm > 1 && cmax > 1 {
		if xnorm > bignum / cmax {
			temp := cmax / bignum
			x[0][0] *= temp
			x[1][0] *= temp
			x[0][1] *= temp
			x[1][1] *= temp
			xnorm *= temp
			scale *= temp
		}
	}
	return x, scale, xnorm, info
}
