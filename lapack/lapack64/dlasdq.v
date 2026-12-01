module lapack64

import math

// dlasdq computes the singular value decomposition (SVD) of a real
// (upper or lower) bidiagonal matrix with diagonal d and off-diagonal e,
// accumulating the transformations if desired. Let the SVD of B be
//
//	B = Q * S * Pᵀ
//
// Letting B have n rows (n+sqre columns when sqre = 1), dlasdq computes
// vt := Pᵀ*vt (ncvt columns), u := u*Q (nru rows) and c := Qᵀ*c (ncc columns).
// All matrices are column-major.
//
// uplo selects an upper or lower bidiagonal matrix B. If sqre = 0, B is
// square (n×n); if sqre = 1, B is (n+1)×n if lower bidiagonal and n×(n+1) if
// upper bidiagonal, in which case vt is (n+1)×ncvt and, for a lower B, u is
// nru×(n+1) and c is (n+1)×ncc. The matrix is first rotated to square upper
// bidiagonal form and then dbdsqr is called.
//
// On exit d contains the singular values in ascending order (this is the
// order expected by dlasd1; dbdsqr itself returns them in decreasing order).
// info is 0 on success, -i if the i-th argument had an illegal value and
// i > 0 if dbdsqr did not converge.
//
// This is a port of the reference LAPACK routine DLASDQ.
//
// dlasdq is an internal routine. It is exported for testing purposes.
pub fn dlasdq(uplo MatrixType, sqre int, n int, ncvt int, nru int, ncc int, mut d []f64, mut e []f64, mut vt []f64, ldvt int, mut u []f64, ldu int, mut c []f64, ldc int) int {
	if uplo != .upper_tri && uplo != .lower_tri {
		return -1
	}
	if sqre < 0 || sqre > 1 {
		return -2
	}
	if n < 0 {
		return -3
	}
	if ncvt < 0 {
		return -4
	}
	if nru < 0 {
		return -5
	}
	if ncc < 0 {
		return -6
	}
	np1 := n + 1
	vt_rows := if uplo == .upper_tri && sqre == 1 { np1 } else { n }
	if (ncvt == 0 && ldvt < 1) || (ncvt > 0 && ldvt < math.max(1, vt_rows)) {
		return -10
	}
	if ldu < math.max(1, nru) {
		return -12
	}
	c_rows := if uplo == .lower_tri && sqre == 1 { np1 } else { n }
	if (ncc == 0 && ldc < 1) || (ncc > 0 && ldc < math.max(1, c_rows)) {
		return -14
	}
	if n == 0 {
		return 0
	}
	mut cs := []f64{len: n}
	mut sn := []f64{len: n}
	mut sqre1 := sqre
	mut lower := uplo == .lower_tri

	// If matrix non-square upper bidiagonal, rotate to be lower bidiagonal.
	// The rotations are on the right.
	if !lower && sqre1 == 1 {
		for i in 0 .. n - 1 {
			cr, sr, r := dlartg(d[i], e[i])
			d[i] = r
			e[i] = sr * d[i + 1]
			d[i + 1] = cr * d[i + 1]
			cs[i] = cr
			sn[i] = sr
		}
		cr, sr, r := dlartg(d[n - 1], e[n - 1])
		d[n - 1] = r
		e[n - 1] = 0.0
		cs[n - 1] = cr
		sn[n - 1] = sr
		lower = true
		sqre1 = 0
		// Update the right singular vectors (rows of vt).
		if ncvt > 0 {
			rot_rows(true, np1, ncvt, mut vt, 0, ldvt, cs, sn)
		}
	}

	// If matrix lower bidiagonal, rotate to be upper bidiagonal by applying
	// Givens rotations on the left.
	if lower {
		for i in 0 .. n - 1 {
			cr, sr, r := dlartg(d[i], e[i])
			d[i] = r
			e[i] = sr * d[i + 1]
			d[i + 1] = cr * d[i + 1]
			cs[i] = cr
			sn[i] = sr
		}
		// If the matrix is (n+1)×n lower bidiagonal, one more rotation is
		// needed.
		if sqre1 == 1 {
			cr, sr, r := dlartg(d[n - 1], e[n - 1])
			d[n - 1] = r
			cs[n - 1] = cr
			sn[n - 1] = sr
		}
		// Update the left singular vectors (columns of u) and c.
		cols := if sqre1 == 0 { n } else { np1 }
		if nru > 0 {
			rot_cols(true, nru, cols, mut u, 0, ldu, cs, sn)
		}
		if ncc > 0 {
			rot_rows(true, cols, ncc, mut c, 0, ldc, cs, sn)
		}
	}

	// Compute the SVD of the reduced real n×n upper bidiagonal matrix.
	info := dbdsqr(.upper_tri, n, ncvt, nru, ncc, mut d, mut e, mut vt, ldvt, mut u, ldu, mut
		c, ldc)
	if info != 0 {
		return info
	}

	// Reverse the order of the singular values (dbdsqr sorts them in
	// decreasing order) together with the vectors.
	mut i := 0
	mut j := n - 1
	for i < j {
		d[i], d[j] = d[j], d[i]
		if ncvt > 0 {
			for col in 0 .. ncvt {
				vt[i + col * ldvt], vt[j + col * ldvt] = vt[j + col * ldvt], vt[i + col * ldvt]
			}
		}
		if nru > 0 {
			for row in 0 .. nru {
				u[row + i * ldu], u[row + j * ldu] = u[row + j * ldu], u[row + i * ldu]
			}
		}
		if ncc > 0 {
			for col in 0 .. ncc {
				c[i + col * ldc], c[j + col * ldc] = c[j + col * ldc], c[i + col * ldc]
			}
		}
		i++
		j--
	}
	return 0
}
