module lapack64

import math
import vsl.blas

// dgeev computes, for an n×n real nonsymmetric column-major matrix A, the
// eigenvalues and, optionally, the left and/or right eigenvectors.
//
// The right eigenvector v(j) of A satisfies A*v(j) = λ(j)*v(j); the left
// eigenvector u(j) satisfies u(j)ᴴ*A = λ(j)*u(j)ᴴ.
//
// The computed eigenvectors are normalized to have Euclidean norm equal to 1
// and largest component real.
//
// Complex conjugate pairs of eigenvalues appear consecutively with the
// positive imaginary part first (wr[j] ± i*wi[j]). If the j-th eigenvalue is
// real, its eigenvector is the j-th column of vr (resp. vl). If the j-th and
// (j+1)-th eigenvalues form a complex pair, columns j and j+1 of vr hold the
// real and imaginary parts of the eigenvector of the eigenvalue with positive
// imaginary part: v(j) = vr[:,j] + i*vr[:,j+1] and v(j+1) = vr[:,j] - i*vr[:,j+1].
//
// jobvl and jobvr select which eigenvectors are computed. On exit a is
// overwritten. wr and wi must have length at least n; vl (ldvl >= n when
// requested, otherwise ldvl >= 1) and vr analogously.
//
// The algorithm is the one of LAPACK DGEEV (BSD-3-Clause, University of
// Tennessee et al.): scale A if its largest entry is outside
// [sqrt(safmin)/eps, eps/sqrt(safmin)], balance (dgebal_cm), reduce to
// Hessenberg form (dgehrd), generate the orthogonal factor (dorghr), compute
// the Schur form with the double-shift QR algorithm (dhseqr), obtain the
// eigenvectors of the quasi-triangular factor (dtrevc3), undo the balancing
// (dgebak_cm), normalize, and undo the scaling.
//
// It returns 0 on success, -i if the i-th argument had an illegal value, and
// i > 0 if the QR algorithm failed to compute all the eigenvalues; in that
// case no eigenvectors have been computed and the elements wr[i:n] and
// wi[i:n] contain the eigenvalues that have converged.
pub fn dgeev(jobvl LeftEigenVectorsJob, jobvr RightEigenVectorsJob, n int, mut a []f64, lda int, mut wr []f64, mut wi []f64, mut vl []f64, ldvl int, mut vr []f64, ldvr int) int {
	wantvl := jobvl == .left_ev_compute
	wantvr := jobvr == .right_ev_compute
	if !wantvl && jobvl != .left_ev_none {
		return -1
	}
	if !wantvr && jobvr != .right_ev_none {
		return -2
	}
	if n < 0 {
		return -3
	}
	if lda < math.max(1, n) {
		return -5
	}
	if ldvl < 1 || (wantvl && ldvl < n) {
		return -9
	}
	if ldvr < 1 || (wantvr && ldvr < n) {
		return -11
	}
	if n == 0 {
		return 0
	}
	if a.len < (n - 1) * lda + n || wr.len < n || wi.len < n {
		return -4
	}
	if (wantvl && vl.len < (n - 1) * ldvl + n) || (wantvr && vr.len < (n - 1) * ldvr + n) {
		return -8
	}
	// Scale A if max element outside range [smlnum, bignum].
	eps := dlamch_p
	smlnum := math.sqrt(dlamch_s) / eps
	bignum := 1.0 / smlnum
	mut dummy := []f64{}
	anrm := dlange(.max_abs, n, n, a, lda, mut dummy)
	if math.is_nan(anrm) || math.is_inf(anrm, 0) {
		return -4
	}
	mut scalea := false
	mut cscale := 1.0
	if anrm > 0 && anrm < smlnum {
		scalea = true
		cscale = smlnum
	} else if anrm > bignum {
		scalea = true
		cscale = bignum
	}
	if scalea {
		dlascl_cm(anrm, cscale, n, n, mut a, lda)
	}
	// Balance the matrix.
	mut scale := []f64{len: n}
	ilo, ihi := dgebal_cm(.permute_scale, n, mut a, lda, mut scale)
	// Reduce to upper Hessenberg form.
	mut tau := []f64{len: math.max(1, n - 1)}
	dgehrd(n, ilo, ihi, mut a, lda, mut tau)
	mut info := 0
	mut side := EigenVectorsSide.ev_right
	if wantvl {
		// Want left eigenvectors. Copy Householder vectors to VL.
		side = .ev_left
		copy_lower_cm(n, a, lda, mut vl, ldvl)
		// Generate orthogonal matrix in VL.
		dorghr(n, ilo, ihi, mut vl, ldvl, tau)
		// Perform QR iteration, accumulating Schur vectors in VL.
		info = dhseqr(.eigenvalues_and_schur, .schur_orig, n, ilo, ihi, mut a, lda, mut wr,
			mut wi, mut vl, ldvl)
		if wantvr {
			// Want left and right eigenvectors. Copy Schur vectors to VR.
			side = .ev_both
			for j in 0 .. n {
				for i in 0 .. n {
					vr[i + j * ldvr] = vl[i + j * ldvl]
				}
			}
		}
	} else if wantvr {
		// Want right eigenvectors. Copy Householder vectors to VR.
		side = .ev_right
		copy_lower_cm(n, a, lda, mut vr, ldvr)
		dorghr(n, ilo, ihi, mut vr, ldvr, tau)
		info = dhseqr(.eigenvalues_and_schur, .schur_orig, n, ilo, ihi, mut a, lda, mut wr,
			mut wi, mut vr, ldvr)
	} else {
		// Compute eigenvalues only.
		mut z := []f64{len: 1}
		info = dhseqr(.eigenvalues_only, .schur_none, n, ilo, ihi, mut a, lda, mut wr, mut
			wi, mut z, 1)
	}
	if info == 0 && (wantvl || wantvr) {
		// Compute left and/or right eigenvectors.
		mut sel := []bool{len: n}
		_, tinfo := dtrevc3(side, .ev_all_mul_q, mut sel, n, a, lda, mut vl, ldvl, mut vr,
			ldvr, n)
		if tinfo != 0 {
			return tinfo
		}
		if wantvl {
			// Undo balancing of left eigenvectors and normalize.
			dgebak_cm(.permute_scale, false, n, ilo, ihi, scale, n, mut vl, ldvl)
			normalize_eigenvectors(n, wi, mut vl, ldvl)
		}
		if wantvr {
			dgebak_cm(.permute_scale, true, n, ilo, ihi, scale, n, mut vr, ldvr)
			normalize_eigenvectors(n, wi, mut vr, ldvr)
		}
	}
	// Undo scaling if necessary.
	if scalea {
		nn := n - info
		if nn > 0 {
			mut wr2 := wr[info..].clone()
			mut wi2 := wi[info..].clone()
			dlascl_cm(cscale, anrm, nn, 1, mut wr2, math.max(nn, 1))
			dlascl_cm(cscale, anrm, nn, 1, mut wi2, math.max(nn, 1))
			for i in 0 .. nn {
				wr[info + i] = wr2[i]
				wi[info + i] = wi2[i]
			}
		}
		if info > 0 {
			nlo := ilo - 1
			mut wr2 := wr[..nlo].clone()
			mut wi2 := wi[..nlo].clone()
			if nlo > 0 {
				dlascl_cm(cscale, anrm, nlo, 1, mut wr2, nlo)
				dlascl_cm(cscale, anrm, nlo, 1, mut wi2, nlo)
			}
			for i in 0 .. nlo {
				wr[i] = wr2[i]
				wi[i] = wi2[i]
			}
		}
	}
	return info
}

// copy_lower_cm copies the lower triangle (including the diagonal) of the n×n
// column-major matrix a to b; the strictly upper triangle of b is untouched.
fn copy_lower_cm(n int, a []f64, lda int, mut b []f64, ldb int) {
	for j in 0 .. n {
		for i in j .. n {
			b[i + j * ldb] = a[i + j * lda]
		}
	}
}

// dlascl_cm multiplies the m×n column-major matrix a by cto/cfrom without
// over/underflow (LAPACK DLASCL, general matrix).
fn dlascl_cm(cfrom f64, cto f64, m int, n int, mut a []f64, lda int) {
	smlnum := dlamch_s
	bignum := 1.0 / smlnum
	mut cfromc := cfrom
	mut ctoc := cto
	mut done := false
	for !done {
		cfrom1 := cfromc * smlnum
		mut mul := 1.0
		if cfrom1 == cfromc {
			// cfromc is an inf. Multiply by a correctly signed zero for
			// finite ctoc, or a nan if ctoc is infinite.
			mul = ctoc / cfromc
			done = true
		} else {
			cto1 := ctoc / bignum
			if cto1 == ctoc {
				// ctoc is either 0 or an inf.
				mul = ctoc
				done = true
				cfromc = 1
			} else if math.abs(cfrom1) > math.abs(ctoc) && ctoc != 0 {
				mul = smlnum
				done = false
				cfromc = cfrom1
			} else if math.abs(cto1) > math.abs(cfromc) {
				mul = bignum
				done = false
				ctoc = cto1
			} else {
				mul = ctoc / cfromc
				done = true
			}
		}
		for j in 0 .. n {
			for i in 0 .. m {
				a[i + j * lda] *= mul
			}
		}
	}
}

// normalize_eigenvectors scales the eigenvector matrix v returned by
// dtrevc3 so that each (real or complex) eigenvector has unit Euclidean norm
// and, for complex vectors, its component of largest magnitude is real.
fn normalize_eigenvectors(n int, wi []f64, mut v []f64, ldv int) {
	mut work := []f64{len: n}
	mut i := 0
	for i < n {
		if wi[i] == 0 {
			scl := 1.0 / blas.dnrm2(n, v[i * ldv..], 1)
			for k in 0 .. n {
				v[k + i * ldv] *= scl
			}
			i++
		} else {
			// wi[i] > 0 by construction: columns i and i+1 form a pair.
			scl := 1.0 / dlapy2(blas.dnrm2(n, v[i * ldv..], 1), blas.dnrm2(n, v[(i + 1) * ldv..],
				1))
			for k in 0 .. n {
				v[k + i * ldv] *= scl
				v[k + (i + 1) * ldv] *= scl
			}
			for k in 0 .. n {
				work[k] = v[k + i * ldv] * v[k + i * ldv] + v[k + (i + 1) * ldv] * v[k +
					(i + 1) * ldv]
			}
			mut kmax := 0
			for k in 1 .. n {
				if work[k] > work[kmax] {
					kmax = k
				}
			}
			cs, sn, _ := dlartg(v[kmax + i * ldv], v[kmax + (i + 1) * ldv])
			for k in 0 .. n {
				x := v[k + i * ldv]
				y := v[k + (i + 1) * ldv]
				v[k + i * ldv] = cs * x + sn * y
				v[k + (i + 1) * ldv] = cs * y - sn * x
			}
			v[kmax + (i + 1) * ldv] = 0
			i += 2
		}
	}
}
