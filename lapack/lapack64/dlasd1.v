module lapack64

import math

// dlasd1 computes the SVD of an upper bidiagonal n×m matrix B (n = nl+nr+1,
// m = n+sqre) with diagonal d and off-diagonal e, where the first nl rows and
// the last nr rows are the already diagonalised subproblems,
//
//	B = [ D1(in)  0     0     0 ]
//	    [ Z1ᵀ     a     Z2ᵀ   b ]
//	    [ 0       0     D2(in) 0 ]
//
// with a = alpha and b = beta the entries of the node row. On entry u and vt
// hold the singular vectors of the two subproblems (u is n×n with the upper
// nl×nl and lower nr×nr blocks populated, vt is m×m, both with leading
// dimensions ldu and ldvt), d[0..nl) and d[nl+1..n) hold their singular
// values in ascending order and idxq (0-based, 1-based values) the
// permutation sorting each half ascending. On exit d holds the singular
// values of B (not sorted), u and vt the updated singular vectors and idxq the
// permutation that sorts d in ascending order.
//
// The returned info is 0 on success and 1 if the secular equation solver
// failed to converge.
//
// This is a port of the reference LAPACK routine DLASD1.
//
// dlasd1 is an internal routine. It is exported for testing purposes.
pub fn dlasd1(nl int, nr int, sqre int, mut d []f64, alpha_in f64, beta_in f64, mut u []f64, ldu int, mut vt []f64, ldvt int, mut idxq []int) int {
	n := nl + nr + 1
	m := n + sqre
	if nl < 1 {
		return -1
	}
	if nr < 1 {
		return -2
	}
	if sqre < 0 || sqre > 1 {
		return -3
	}
	ldu2 := n
	ldvt2 := m

	mut z := []f64{len: m + 2}
	mut dsigma := []f64{len: n + 2}
	mut u2 := []f64{len: ldu2 * n}
	mut vt2 := []f64{len: ldvt2 * m}
	mut idx := []int{len: n + 2}
	mut idxc := []int{len: n + 2}
	mut coltyp := []int{len: n + 6}
	mut idxp := []int{len: n + 2}

	// Scale.
	mut alpha := alpha_in
	mut beta := beta_in
	mut orgnrm := math.max(math.abs(alpha), math.abs(beta))
	d[nl] = 0.0
	for i in 0 .. n {
		if math.abs(d[i]) > orgnrm {
			orgnrm = math.abs(d[i])
		}
	}
	if orgnrm > 0 {
		for i in 0 .. n {
			d[i] /= orgnrm
		}
		alpha /= orgnrm
		beta /= orgnrm
	}

	// Deflate singular values.
	k := dlasd2(nl, nr, sqre, mut d, mut z, alpha, beta, mut u, ldu, mut vt, ldvt, mut
		dsigma, mut u2, ldu2, mut vt2, ldvt2, mut idxp, mut idx, mut idxc, idxq, mut coltyp)

	// Solve the secular equation and update the singular vectors.
	mut q := []f64{len: k * k}
	info := dlasd3(nl, nr, sqre, k, mut d, mut q, k, mut dsigma, mut u, ldu, u2, ldu2, mut
		vt, ldvt, mut vt2, ldvt2, idxc, coltyp, mut z)
	if info != 0 {
		return info
	}

	// Unscale.
	if orgnrm > 0 {
		for i in 0 .. n {
			d[i] *= orgnrm
		}
	}

	// Prepare the idxq sorting permutation.
	dlamrg(k, n - k, d, 1, -1, mut idxq)
	return 0
}
