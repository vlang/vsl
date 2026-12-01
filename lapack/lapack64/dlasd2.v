module lapack64

import math

// ix returns the offset of the 1-based element (i, j) of a column-major
// matrix with leading dimension ld. It keeps the divide and conquer routines
// close to the reference Fortran indexing.
@[inline]
fn ixm(i int, j int, ld int) int {
	return (i - 1) + (j - 1) * ld
}

// dlasd2 merges the two sets of singular values together into a single sorted
// set. Then it tries to deflate the size of the problem. There are two ways
// in which deflation can occur: when two or more singular values are close
// together or if there is a tiny entry in the z vector. For each such
// occurrence the order of the related secular equation problem is reduced by
// one.
//
// nl and nr are the dimensions of the upper and lower subproblems, n = nl+nr+1
// and m = n+sqre. d (length n) holds the singular values of the two
// subproblems (d[0..nl) and d[nl+1..n), each ascending) and on exit the
// deflated values are stored in d[k..n). The routine returns k, the order of
// the secular equation that remains to be solved; on exit dsigma[1..=k],
// z[1..=k] and the first k columns of u2 / rows of vt2 define it for dlasd3.
//
// The arrays z, dsigma, idxp, idx, idxc and coltyp are 1-based work arrays
// (element 0 is unused) of length at least m+1 (n+1 for the integer arrays;
// coltyp needs max(n+1, 5)); u2 is n×n (leading dimension ldu2 >= n), vt2 is
// m×m (ldvt2 >= m). idxq (0-based, holding 1-based indices) is the
// permutation that sorts the two subproblems of d separately into ascending
// order.
//
// On exit coltyp[1..=4] hold the number of columns of each type: 1 nonzero
// in the upper half only, 2 nonzero in the lower half only, 3 dense, 4
// deflated.
//
// This is a port of the reference LAPACK routine DLASD2.
//
// dlasd2 is an internal routine. It is exported for testing purposes.
pub fn dlasd2(nl int, nr int, sqre int, mut d []f64, mut z []f64, alpha f64, beta f64, mut u []f64, ldu int, mut vt []f64, ldvt int, mut dsigma []f64, mut u2 []f64, ldu2 int, mut vt2 []f64, ldvt2 int, mut idxp []int, mut idx []int, mut idxc []int, idxq []int, mut coltyp []int) int {
	n := nl + nr + 1
	m := n + sqre
	nlp1 := nl + 1
	nlp2 := nl + 2

	// 1-based copies of d and of the permutation.
	mut dd := []f64{len: n + 1}
	for i in 1 .. n + 1 {
		dd[i] = d[i - 1]
	}
	mut iq := []int{len: n + 2}

	// Generate the first part of the vector z; and move the singular values
	// in the first part of d one position backward.
	z1 := alpha * vt[ixm(nlp1, nlp1, ldvt)]
	z[1] = z1
	for i := nl; i >= 1; i-- {
		z[i + 1] = alpha * vt[ixm(i, nlp1, ldvt)]
		dd[i + 1] = dd[i]
		iq[i + 1] = idxq[i - 1] + 1
	}
	// Generate the second part of the vector z.
	for i in nlp2 .. m + 1 {
		z[i] = beta * vt[ixm(i, nlp2, ldvt)]
	}
	// Initialize some reference arrays.
	for i in 2 .. nlp1 + 1 {
		coltyp[i] = 1
	}
	for i in nlp2 .. n + 1 {
		coltyp[i] = 2
	}
	// Sort the singular values into increasing order.
	for i in nlp2 .. n + 1 {
		iq[i] = idxq[i - 1] + nlp1
	}
	// dsigma, idxc and the first column of u2 are used as storage space.
	for i in 2 .. n + 1 {
		dsigma[i] = dd[iq[i]]
		u2[ixm(i, 1, ldu2)] = z[iq[i]]
		idxc[i] = coltyp[iq[i]]
	}
	mut idx_view := unsafe { idx[2..] }
	dlamrg(nl, nr, dsigma[2..], 1, 1, mut idx_view)
	for i in 2 .. n + 1 {
		idxi := 1 + idx[i]
		dd[i] = dsigma[idxi]
		z[i] = u2[ixm(idxi, 1, ldu2)]
		coltyp[i] = idxc[idxi]
	}

	// Calculate the allowable deflation tolerance.
	eps := dlamch_e
	mut tol := math.max(math.abs(alpha), math.abs(beta))
	tol = 8.0 * eps * math.max(math.abs(dd[n]), tol)

	// There are 2 kinds of deflation -- first a value in the z-vector is
	// small, second two (or more) singular values are very close together
	// (their difference is small).
	//
	// If the value in the z-vector is small, we simply permute the array so
	// that the corresponding singular value is moved to the end.
	//
	// If two values in the d-vector are close, we perform a two-sided
	// rotation designed to make one of the corresponding z-vector entries
	// zero, and then permute the array so that the deflated singular value is
	// moved to the end.
	mut k := 1
	mut k2 := n + 1
	mut jprev := 0
	mut found := false
	for j in 2 .. n + 1 {
		if math.abs(z[j]) <= tol {
			// Deflate due to small z component.
			k2--
			idxp[k2] = j
			coltyp[j] = 4
		} else {
			jprev = j
			found = true
			break
		}
	}
	if found {
		mut j := jprev
		for {
			j++
			if j > n {
				break
			}
			if math.abs(z[j]) <= tol {
				// Deflate due to small z component.
				k2--
				idxp[k2] = j
				coltyp[j] = 4
			} else if math.abs(dd[j] - dd[jprev]) <= tol {
				// Check if singular values are close enough to allow deflation.
				// Deflation is possible.
				mut s := z[jprev]
				mut c := z[j]
				// Find sqrt(a²+b²) without overflow or destructive underflow.
				tau := dlapy2(c, s)
				c /= tau
				s = -s / tau
				z[j] = tau
				z[jprev] = 0.0
				// Apply back the Givens rotation to the left and right
				// singular vector matrices.
				mut idxjp := iq[idx[jprev] + 1]
				mut idxj := iq[idx[j] + 1]
				if idxjp <= nlp1 {
					idxjp--
				}
				if idxj <= nlp1 {
					idxj--
				}
				rot_col_cols(n, mut u, (idxjp - 1) * ldu, (idxj - 1) * ldu, 1, c, s)
				rot_col_cols(m, mut vt, idxjp - 1, idxj - 1, ldvt, c, s)
				if coltyp[j] != coltyp[jprev] {
					coltyp[j] = 3
				}
				coltyp[jprev] = 4
				k2--
				idxp[k2] = jprev
				jprev = j
			} else {
				k++
				u2[ixm(k, 1, ldu2)] = z[jprev]
				dsigma[k] = dd[jprev]
				idxp[k] = jprev
				jprev = j
			}
		}
		// Record the last singular value.
		k++
		u2[ixm(k, 1, ldu2)] = z[jprev]
		dsigma[k] = dd[jprev]
		idxp[k] = jprev
	}

	// Count up the total number of the various types of columns, then form a
	// permutation which positions the four column types into four groups of
	// uniform structure (same sparsity pattern) columns.
	mut ctot := [0, 0, 0, 0, 0]
	for j in 2 .. n + 1 {
		ctot[coltyp[j]]++
	}
	// psm[t] = position in the submatrix of the columns of type t.
	mut psm := [0, 2, 0, 0, 0]
	psm[2] = 2 + ctot[1]
	psm[3] = psm[2] + ctot[2]
	psm[4] = psm[3] + ctot[3]
	// Fill out the idxc array so that the permutation which it induces will
	// place all type-1 columns first, all type-2 columns next, then all
	// type-3's, and finally all type-4's, starting from the second column.
	// This applies similarly to the rows of vt.
	for j in 2 .. n + 1 {
		jp := idxp[j]
		ct := coltyp[jp]
		idxc[psm[ct]] = j
		psm[ct]++
	}

	// Sort the singular values and corresponding singular vectors into
	// dsigma, u2, and vt2 respectively. The singular values/vectors which
	// were not deflated go into the first k slots of dsigma, u2, and vt2
	// respectively, while those which were deflated go into the last n - k
	// slots, except that the first column/row will be treated separately.
	for j in 2 .. n + 1 {
		jp := idxp[j]
		dsigma[j] = dd[jp]
		mut idxj := iq[idx[idxp[idxc[j]]] + 1]
		if idxj <= nlp1 {
			idxj--
		}
		for r in 0 .. n {
			u2[(j - 1) * ldu2 + r] = u[(idxj - 1) * ldu + r]
		}
		for c in 0 .. m {
			vt2[(j - 1) + c * ldvt2] = vt[(idxj - 1) + c * ldvt]
		}
	}

	// Determine dsigma(1), dsigma(2) and z(1).
	dsigma[1] = 0.0
	hlftol := tol / 2.0
	if math.abs(dsigma[2]) <= hlftol {
		dsigma[2] = hlftol
	}
	mut cc := 1.0
	mut ss := 0.0
	if m > n {
		z[1] = dlapy2(z1, z[m])
		if z[1] <= tol {
			cc = 1.0
			ss = 0.0
			z[1] = tol
		} else {
			cc = z1 / z[1]
			ss = z[m] / z[1]
		}
	} else {
		if math.abs(z1) <= tol {
			z[1] = tol
		} else {
			z[1] = z1
		}
	}

	// Move the rest of the updating row to z.
	for i in 2 .. k + 1 {
		z[i] = u2[ixm(i, 1, ldu2)]
	}

	// Determine the first column of u2, the first row of vt2 and the last row
	// of vt.
	for i in 1 .. n + 1 {
		u2[ixm(i, 1, ldu2)] = 0.0
	}
	u2[ixm(nlp1, 1, ldu2)] = 1.0
	if m > n {
		for i in 1 .. nlp1 + 1 {
			vt[ixm(m, i, ldvt)] = -ss * vt[ixm(nlp1, i, ldvt)]
			vt2[ixm(1, i, ldvt2)] = cc * vt[ixm(nlp1, i, ldvt)]
		}
		for i in nlp2 .. m + 1 {
			vt2[ixm(1, i, ldvt2)] = ss * vt[ixm(m, i, ldvt)]
			vt[ixm(m, i, ldvt)] = cc * vt[ixm(m, i, ldvt)]
		}
	} else {
		for i in 1 .. m + 1 {
			vt2[ixm(1, i, ldvt2)] = vt[ixm(nlp1, i, ldvt)]
		}
	}
	if m > n {
		for i in 1 .. m + 1 {
			vt2[ixm(m, i, ldvt2)] = vt[ixm(m, i, ldvt)]
		}
	}

	// The deflated singular values and their corresponding vectors go into
	// the back of d, u, and v respectively.
	if n > k {
		for i in k + 1 .. n + 1 {
			d[i - 1] = dsigma[i]
		}
		for j in k + 1 .. n + 1 {
			for r in 0 .. n {
				u[(j - 1) * ldu + r] = u2[(j - 1) * ldu2 + r]
			}
		}
		for c in 0 .. m {
			for i in k + 1 .. n + 1 {
				vt[(i - 1) + c * ldvt] = vt2[(i - 1) + c * ldvt2]
			}
		}
	}

	// Copy ctot into coltyp for referencing in dlasd3.
	for j in 1 .. 5 {
		coltyp[j] = ctot[j]
	}
	return k
}

// rot_col_cols applies the plane rotation (c, s) to the two vectors of length
// n that start at offsets xo and yo of a with the given stride:
// x := c*x + s*y, y := c*y - s*x (drot).
fn rot_col_cols(n int, mut a []f64, xo int, yo int, inc int, c f64, s f64) {
	for i in 0 .. n {
		x := a[xo + i * inc]
		y := a[yo + i * inc]
		a[xo + i * inc] = c * x + s * y
		a[yo + i * inc] = c * y - s * x
	}
}
