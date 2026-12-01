module lapack64

import math
import vsl.blas

// gemm_cm_k is gemm_cm that also handles an empty inner dimension: with
// k = 0 the product is empty and c is only scaled by beta.
fn gemm_cm_k(ta blas.Transpose, tb blas.Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int) {
	if m <= 0 || n <= 0 {
		return
	}
	if k <= 0 {
		if beta != 1.0 {
			for j in 0 .. n {
				for i in 0 .. m {
					c[i + j * ldc] = if beta == 0.0 { 0.0 } else { beta * c[i + j * ldc] }
				}
			}
		}
		return
	}
	gemm_cm(ta, tb, m, n, k, alpha, a, lda, b, ldb, beta, mut c, ldc)
}

// dlasd3 finds all the square roots of the roots of the secular equation, as
// defined by the values in dsigma and z, and then updates the singular
// vectors by matrix multiplication.
//
// nl and nr are the dimensions of the subproblems, n = nl+nr+1, m = n+sqre
// and k is the order of the secular equation left after deflation by dlasd2.
// On exit d[0..k) holds the updated singular values (in ascending order), the
// first k columns of u hold the left singular vectors and the first k rows of
// vt the right singular vectors; the deflated vectors (columns k+1..n of u2
// and rows k+1..n of vt2 as copied by dlasd2) are untouched.
//
// q is a k×k work matrix (leading dimension ldq >= k). dsigma, z, idxc and
// ctot (the column counts returned in coltyp[1..=4] by dlasd2) are 1-based
// arrays as in dlasd2.
//
// It returns info: 0 on success and 1 if the secular equation solver failed
// to converge.
//
// This is a port of the reference LAPACK routine DLASD3.
//
// dlasd3 is an internal routine. It is exported for testing purposes.
pub fn dlasd3(nl int, nr int, sqre int, k int, mut d []f64, mut q []f64, ldq int, mut dsigma []f64, mut u []f64, ldu int, u2 []f64, ldu2 int, mut vt []f64, ldvt int, mut vt2 []f64, ldvt2 int, idxc []int, ctot []int, mut z []f64) int {
	n := nl + nr + 1
	m := n + sqre
	nlp1 := nl + 1
	nlp2 := nl + 2

	if k == 1 {
		d[0] = math.abs(z[1])
		for c in 0 .. m {
			vt[c * ldvt] = vt2[c * ldvt2]
		}
		if z[1] > 0 {
			for r in 0 .. n {
				u[r] = u2[r]
			}
		} else {
			for r in 0 .. n {
				u[r] = -u2[r]
			}
		}
		return 0
	}

	// (The reference routine also replaces dsigma(i) by
	// dlamc3(dsigma(i), dsigma(i)) - dsigma(i) to defeat extended-precision
	// arithmetic; that is the identity in IEEE double arithmetic.)

	// Keep a copy of z.
	for i in 1 .. k + 1 {
		q[i - 1] = z[i]
	}

	// Normalize z.
	mut rho := 0.0
	{
		mut scale := 0.0
		mut ssq := 1.0
		for i in 1 .. k + 1 {
			a := math.abs(z[i])
			if a != 0.0 {
				if scale < a {
					ssq = 1.0 + ssq * (scale / a) * (scale / a)
					scale = a
				} else {
					ssq += (a / scale) * (a / scale)
				}
			}
		}
		rho = scale * math.sqrt(ssq)
	}
	if rho == 0.0 || math.is_nan(rho) || math.is_inf(rho, 0) {
		return 1
	}
	for i in 1 .. k + 1 {
		z[i] /= rho
	}
	rho = rho * rho

	// Find the new singular values.
	for j in 1 .. k + 1 {
		mut delta := unsafe { u[(j - 1) * ldu..] }
		mut work := unsafe { vt[(j - 1) * ldvt..] }
		sigma, info := dlasd4(k, j, dsigma[1..], z[1..], mut delta, rho, mut work)
		if info != 0 {
			return info
		}
		d[j - 1] = sigma
	}

	// Compute updated z.
	for i in 1 .. k + 1 {
		mut zi := u[ixm(i, k, ldu)] * vt[ixm(i, k, ldvt)]
		for j in 1 .. i {
			zi *= u[ixm(i, j, ldu)] * vt[ixm(i, j, ldvt)] / (dsigma[i] - dsigma[j]) / (dsigma[i] +
				dsigma[j])
		}
		for j in i .. k {
			zi *= u[ixm(i, j, ldu)] * vt[ixm(i, j, ldvt)] / (dsigma[i] - dsigma[j + 1]) / (dsigma[i] +
				dsigma[j + 1])
		}
		z[i] = math.copysign(math.sqrt(math.abs(zi)), q[i - 1])
	}

	// Compute left singular vectors of the modified diagonal matrix, and
	// store related information for the right singular vectors.
	for i in 1 .. k + 1 {
		vt[ixm(1, i, ldvt)] = z[1] / u[ixm(1, i, ldu)] / vt[ixm(1, i, ldvt)]
		u[ixm(1, i, ldu)] = -1.0
		for j in 2 .. k + 1 {
			vt[ixm(j, i, ldvt)] = z[j] / u[ixm(j, i, ldu)] / vt[ixm(j, i, ldvt)]
			u[ixm(j, i, ldu)] = dsigma[j] * vt[ixm(j, i, ldvt)]
		}
		temp := col_nrm2(k, u, (i - 1) * ldu)
		q[ixm(1, i, ldq)] = u[ixm(1, i, ldu)] / temp
		for j in 2 .. k + 1 {
			jc := idxc[j]
			q[ixm(j, i, ldq)] = u[ixm(jc, i, ldu)] / temp
		}
	}

	// Update the left singular vector matrix.
	if k == 2 {
		gemm_cm_k(.no_trans, .no_trans, n, k, k, 1.0, u2, ldu2, q, ldq, 0.0, mut u, ldu)
	} else {
		if ctot[1] > 0 {
			gemm_cm_k(.no_trans, .no_trans, nl, k, ctot[1], 1.0, u2[ldu2..], ldu2, q[1..],
				ldq, 0.0, mut u, ldu)
			if ctot[3] > 0 {
				ktemp := 2 + ctot[1] + ctot[2]
				gemm_cm_k(.no_trans, .no_trans, nl, k, ctot[3], 1.0, u2[(ktemp - 1) * ldu2..],
					ldu2, q[ktemp - 1..], ldq, 1.0, mut u, ldu)
			}
		} else if ctot[3] > 0 {
			ktemp := 2 + ctot[1] + ctot[2]
			gemm_cm_k(.no_trans, .no_trans, nl, k, ctot[3], 1.0, u2[(ktemp - 1) * ldu2..],
				ldu2, q[ktemp - 1..], ldq, 0.0, mut u, ldu)
		} else {
			for j in 0 .. k {
				for r in 0 .. nl {
					u[r + j * ldu] = u2[r + j * ldu2]
				}
			}
		}
		for j in 0 .. k {
			u[(nlp1 - 1) + j * ldu] = q[j * ldq]
		}
		ktemp := 2 + ctot[1]
		ctemp := ctot[2] + ctot[3]
		mut ur := unsafe { u[nlp2 - 1..] }
		gemm_cm_k(.no_trans, .no_trans, nr, k, ctemp, 1.0, u2[(ktemp - 1) * ldu2 + nlp2 - 1..],
			ldu2, q[ktemp - 1..], ldq, 0.0, mut ur, ldu)
	}

	// Generate the right singular vectors.
	for i in 1 .. k + 1 {
		temp := col_nrm2(k, vt, (i - 1) * ldvt)
		q[ixm(i, 1, ldq)] = vt[ixm(1, i, ldvt)] / temp
		for j in 2 .. k + 1 {
			jc := idxc[j]
			q[ixm(i, j, ldq)] = vt[ixm(jc, i, ldvt)] / temp
		}
	}

	// Update the right singular vector matrix.
	if k == 2 {
		gemm_cm_k(.no_trans, .no_trans, k, m, k, 1.0, q, ldq, vt2, ldvt2, 0.0, mut vt, ldvt)
		return 0
	}
	mut ktemp := 1 + ctot[1]
	gemm_cm_k(.no_trans, .no_trans, k, nlp1, ktemp, 1.0, q, ldq, vt2, ldvt2, 0.0, mut vt,
		ldvt)
	ktemp = 2 + ctot[1] + ctot[2]
	if ctot[3] > 0 && ktemp <= ldvt2 {
		gemm_cm_k(.no_trans, .no_trans, k, nlp1, ctot[3], 1.0, q[(ktemp - 1) * ldq..],
			ldq, vt2[ktemp - 1..], ldvt2, 1.0, mut vt, ldvt)
	}
	ktemp = ctot[1] + 1
	nrp1 := nr + sqre
	if ktemp > 1 {
		for i in 0 .. k {
			q[i + (ktemp - 1) * ldq] = q[i]
		}
		for c in 0 .. m {
			vt2[(ktemp - 1) + c * ldvt2] = vt2[c * ldvt2]
		}
	}
	ctemp := 1 + ctot[2] + ctot[3]
	mut vtr := unsafe { vt[(nlp2 - 1) * ldvt..] }
	gemm_cm_k(.no_trans, .no_trans, k, nrp1, ctemp, 1.0, q[(ktemp - 1) * ldq..], ldq,
		vt2[(ktemp - 1) + (nlp2 - 1) * ldvt2..], ldvt2, 0.0, mut vtr, ldvt)
	return 0
}

// col_nrm2 returns the Euclidean norm of the n contiguous entries of x that
// start at offset off, computed without unnecessary overflow or underflow.
fn col_nrm2(n int, x []f64, off int) f64 {
	mut scale := 0.0
	mut ssq := 1.0
	for i in 0 .. n {
		a := math.abs(x[off + i])
		if a != 0.0 {
			if scale < a {
				ssq = 1.0 + ssq * (scale / a) * (scale / a)
				scale = a
			} else {
				ssq += (a / scale) * (a / scale)
			}
		}
	}
	return scale * math.sqrt(ssq)
}
