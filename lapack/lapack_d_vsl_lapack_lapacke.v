module lapack

import vsl.blas

fn C.LAPACKE_dgesv(matrix_layout int, n int, nrhs int, a &f64, lda int, ipiv &i32, b &f64, ldb int) int

fn C.LAPACKE_dgesvd(matrix_layout int, jobu u8, jobvt u8, m int, n int, a &f64, lda int, s &f64, u &f64, ldu int, vt &f64, ldvt int, superb &f64) int

fn C.LAPACKE_dgesdd(matrix_layout int, jobz u8, m int, n int, a &f64, lda int, s &f64, u &f64, ldu int, vt &f64, ldvt int) int

fn C.LAPACKE_dgetrf(matrix_layout int, m int, n int, a &f64, lda int, ipiv &i32) int

fn C.LAPACKE_dgetri(matrix_layout int, n int, a &f64, lda int, ipiv &i32) int

fn C.LAPACKE_dpotrf(matrix_layout int, uplo u8, n int, a &f64, lda int) int

fn C.LAPACKE_dgeev(matrix_layout int, calc_vl u8, calc_vr u8, n int, a &f64, lda int, wr &f64, wi &f64, vl &f64, ldvl_ int, vr &f64, ldvr_ int) int

fn C.LAPACKE_dsyev(matrix_layout int, jobz u8, uplo u8, n int, a &f64, lda int, w &f64) int

fn C.LAPACKE_dgebal(matrix_layout int, job u8, n int, a &f64, lda int, ilo int, ihi int, scale &f64) int

fn C.LAPACKE_dgehrd(matrix_layout int, n int, ilo int, ihi int, a &f64, lda int, tau &f64, work &f64, lwork int) int

// QR Factorization family
fn C.LAPACKE_sgeqrf(matrix_layout int, m int, n int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_dgeqrf(matrix_layout int, m int, n int, a &f64, lda int, tau &f64) int
fn C.LAPACKE_cgeqrf(matrix_layout int, m int, n int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zgeqrf(matrix_layout int, m int, n int, a voidptr, lda int, tau voidptr) int

fn C.LAPACKE_sorgqr(matrix_layout int, m int, n int, k int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_dorgqr(matrix_layout int, m int, n int, k int, a &f64, lda int, tau &f64) int
fn C.LAPACKE_cungqr(matrix_layout int, m int, n int, k int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zungqr(matrix_layout int, m int, n int, k int, a voidptr, lda int, tau voidptr) int

fn C.LAPACKE_sormqr(matrix_layout int, side u8, trans u8, m int, n int, k int, a &f32, lda int, tau &f32, c &f32, ldc int) int
fn C.LAPACKE_dormqr(matrix_layout int, side u8, trans u8, m int, n int, k int, a &f64, lda int, tau &f64, c &f64, ldc int) int
fn C.LAPACKE_cunmqr(matrix_layout int, side u8, trans u8, m int, n int, k int, a voidptr, lda int, tau voidptr, c voidptr, ldc int) int
fn C.LAPACKE_zunmqr(matrix_layout int, side u8, trans u8, m int, n int, k int, a voidptr, lda int, tau voidptr, c voidptr, ldc int) int

// LQ Factorization family
fn C.LAPACKE_sgelqf(matrix_layout int, m int, n int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_dgelqf(matrix_layout int, m int, n int, a &f64, lda int, tau &f64) int
fn C.LAPACKE_cgelqf(matrix_layout int, m int, n int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zgelqf(matrix_layout int, m int, n int, a voidptr, lda int, tau voidptr) int

fn C.LAPACKE_sorglq(matrix_layout int, m int, n int, k int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_dorglq(matrix_layout int, m int, n int, k int, a &f64, lda int, tau &f64) int
fn C.LAPACKE_cunglq(matrix_layout int, m int, n int, k int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zunglq(matrix_layout int, m int, n int, k int, a voidptr, lda int, tau voidptr) int

fn C.LAPACKE_sormlq(matrix_layout int, side u8, trans u8, m int, n int, k int, a &f32, lda int, tau &f32, c &f32, ldc int) int
fn C.LAPACKE_dormlq(matrix_layout int, side u8, trans u8, m int, n int, k int, a &f64, lda int, tau &f64, c &f64, ldc int) int
fn C.LAPACKE_cunmlq(matrix_layout int, side u8, trans u8, m int, n int, k int, a voidptr, lda int, tau voidptr, c voidptr, ldc int) int
fn C.LAPACKE_zunmlq(matrix_layout int, side u8, trans u8, m int, n int, k int, a voidptr, lda int, tau voidptr, c voidptr, ldc int) int

// Enhanced LU Factorization
fn C.LAPACKE_sgetrf(matrix_layout int, m int, n int, a &f32, lda int, ipiv &int) int
fn C.LAPACKE_cgetrf(matrix_layout int, m int, n int, a voidptr, lda int, ipiv &int) int
fn C.LAPACKE_zgetrf(matrix_layout int, m int, n int, a voidptr, lda int, ipiv &int) int

fn C.LAPACKE_sgetri(matrix_layout int, n int, a &f32, lda int, ipiv &int) int
fn C.LAPACKE_cgetri(matrix_layout int, n int, a voidptr, lda int, ipiv &int) int
fn C.LAPACKE_zgetri(matrix_layout int, n int, a voidptr, lda int, ipiv &int) int

fn C.LAPACKE_sgetrs(matrix_layout int, trans u8, n int, nrhs int, a &f32, lda int, ipiv &int, b &f32, ldb int) int
fn C.LAPACKE_dgetrs(matrix_layout int, trans u8, n int, nrhs int, a &f64, lda int, ipiv &int, b &f64, ldb int) int
fn C.LAPACKE_cgetrs(matrix_layout int, trans u8, n int, nrhs int, a voidptr, lda int, ipiv &int, b voidptr, ldb int) int
fn C.LAPACKE_zgetrs(matrix_layout int, trans u8, n int, nrhs int, a voidptr, lda int, ipiv &int, b voidptr, ldb int) int

fn C.LAPACKE_sgecon(matrix_layout int, norm u8, n int, a &f32, lda int, anorm f32, rcond &f32) int
fn C.LAPACKE_dgecon(matrix_layout int, norm u8, n int, a &f64, lda int, anorm f64, rcond &f64) int
fn C.LAPACKE_cgecon(matrix_layout int, norm u8, n int, a voidptr, lda int, anorm f32, rcond &f32) int
fn C.LAPACKE_zgecon(matrix_layout int, norm u8, n int, a voidptr, lda int, anorm f64, rcond &f64) int

// Cholesky Factorization
fn C.LAPACKE_spotrf(matrix_layout int, uplo u8, n int, a &f32, lda int) int
fn C.LAPACKE_cpotrf(matrix_layout int, uplo u8, n int, a voidptr, lda int) int
fn C.LAPACKE_zpotrf(matrix_layout int, uplo u8, n int, a voidptr, lda int) int

fn C.LAPACKE_spotri(matrix_layout int, uplo u8, n int, a &f32, lda int) int
fn C.LAPACKE_dpotri(matrix_layout int, uplo u8, n int, a &f64, lda int) int
fn C.LAPACKE_cpotri(matrix_layout int, uplo u8, n int, a voidptr, lda int) int
fn C.LAPACKE_zpotri(matrix_layout int, uplo u8, n int, a voidptr, lda int) int

fn C.LAPACKE_spotrs(matrix_layout int, uplo u8, n int, nrhs int, a &f32, lda int, b &f32, ldb int) int
fn C.LAPACKE_dpotrs(matrix_layout int, uplo u8, n int, nrhs int, a &f64, lda int, b &f64, ldb int) int
fn C.LAPACKE_cpotrs(matrix_layout int, uplo u8, n int, nrhs int, a voidptr, lda int, b voidptr, ldb int) int
fn C.LAPACKE_zpotrs(matrix_layout int, uplo u8, n int, nrhs int, a voidptr, lda int, b voidptr, ldb int) int

fn C.LAPACKE_spocon(matrix_layout int, uplo u8, n int, a &f32, lda int, anorm f32, rcond &f32) int
fn C.LAPACKE_dpocon(matrix_layout int, uplo u8, n int, a &f64, lda int, anorm f64, rcond &f64) int
fn C.LAPACKE_cpocon(matrix_layout int, uplo u8, n int, a voidptr, lda int, anorm f32, rcond &f32) int
fn C.LAPACKE_zpocon(matrix_layout int, uplo u8, n int, a voidptr, lda int, anorm f64, rcond &f64) int

// Symmetric eigenvalue problems
fn C.LAPACKE_ssyev(matrix_layout int, jobz u8, uplo u8, n int, a &f32, lda int, w &f32) int
fn C.LAPACKE_cheev(matrix_layout int, jobz u8, uplo u8, n int, a voidptr, lda int, w &f32) int
fn C.LAPACKE_zheev(matrix_layout int, jobz u8, uplo u8, n int, a voidptr, lda int, w &f64) int

fn C.LAPACKE_ssyevd(matrix_layout int, jobz u8, uplo u8, n int, a &f32, lda int, w &f32) int
fn C.LAPACKE_dsyevd(matrix_layout int, jobz u8, uplo u8, n int, a &f64, lda int, w &f64) int
fn C.LAPACKE_cheevd(matrix_layout int, jobz u8, uplo u8, n int, a voidptr, lda int, w &f32) int
fn C.LAPACKE_zheevd(matrix_layout int, jobz u8, uplo u8, n int, a voidptr, lda int, w &f64) int

fn C.LAPACKE_ssyevr(matrix_layout int, jobz u8, range u8, uplo u8, n int, a &f32, lda int, vl f32, vu f32, il int, iu int, abstol f32, m &int, w &f32, z &f32, ldz int, isuppz &int) int
fn C.LAPACKE_dsyevr(matrix_layout int, jobz u8, range u8, uplo u8, n int, a &f64, lda int, vl f64, vu f64, il int, iu int, abstol f64, m &int, w &f64, z &f64, ldz int, isuppz &int) int
fn C.LAPACKE_cheevr(matrix_layout int, jobz u8, range u8, uplo u8, n int, a voidptr, lda int, vl f32, vu f32, il int, iu int, abstol f32, m &int, w &f32, z voidptr, ldz int, isuppz &int) int
fn C.LAPACKE_zheevr(matrix_layout int, jobz u8, range u8, uplo u8, n int, a voidptr, lda int, vl f64, vu f64, il int, iu int, abstol f64, m &int, w &f64, z voidptr, ldz int, isuppz &int) int

// General eigenvalue problems
fn C.LAPACKE_sgeev(matrix_layout int, calc_vl u8, calc_vr u8, n int, a &f32, lda int, wr &f32, wi &f32, vl &f32, ldvl int, vr &f32, ldvr int) int
fn C.LAPACKE_cgeev(matrix_layout int, calc_vl u8, calc_vr u8, n int, a voidptr, lda int, w voidptr, vl voidptr, ldvl int, vr voidptr, ldvr int) int
fn C.LAPACKE_zgeev(matrix_layout int, calc_vl u8, calc_vr u8, n int, a voidptr, lda int, w voidptr, vl voidptr, ldvl int, vr voidptr, ldvr int) int

// SVD - Singular Value Decomposition
fn C.LAPACKE_sgesvd(matrix_layout int, jobu u8, jobvt u8, m int, n int, a &f32, lda int, s &f32, u &f32, ldu int, vt &f32, ldvt int, superb &f32) int
fn C.LAPACKE_cgesvd(matrix_layout int, jobu u8, jobvt u8, m int, n int, a voidptr, lda int, s &f32, u voidptr, ldu int, vt voidptr, ldvt int, superb &f32) int
fn C.LAPACKE_zgesvd(matrix_layout int, jobu u8, jobvt u8, m int, n int, a voidptr, lda int, s &f64, u voidptr, ldu int, vt voidptr, ldvt int, superb &f64) int

fn C.LAPACKE_sgesdd(matrix_layout int, jobz u8, m int, n int, a &f32, lda int, s &f32, u &f32, ldu int, vt &f32, ldvt int) int
fn C.LAPACKE_dgesdd(matrix_layout int, jobz u8, m int, n int, a &f64, lda int, s &f64, u &f64, ldu int, vt &f64, ldvt int) int
fn C.LAPACKE_cgesdd(matrix_layout int, jobz u8, m int, n int, a voidptr, lda int, s &f32, u voidptr, ldu int, vt voidptr, ldvt int) int
fn C.LAPACKE_zgesdd(matrix_layout int, jobz u8, m int, n int, a voidptr, lda int, s &f64, u voidptr, ldu int, vt voidptr, ldvt int) int

// Matrix balancing and reduction
fn C.LAPACKE_sgebal(matrix_layout int, job u8, n int, a &f32, lda int, ilo &int, ihi &int, scale &f32) int
fn C.LAPACKE_cgebal(matrix_layout int, job u8, n int, a voidptr, lda int, ilo &int, ihi &int, scale &f32) int
fn C.LAPACKE_zgebal(matrix_layout int, job u8, n int, a voidptr, lda int, ilo &int, ihi &int, scale &f64) int

fn C.LAPACKE_sgebak(matrix_layout int, job u8, side u8, n int, ilo int, ihi int, scale &f32, m int, v &f32, ldv int) int
fn C.LAPACKE_dgebak(matrix_layout int, job u8, side u8, n int, ilo int, ihi int, scale &f64, m int, v &f64, ldv int) int
fn C.LAPACKE_cgebak(matrix_layout int, job u8, side u8, n int, ilo int, ihi int, scale &f32, m int, v voidptr, ldv int) int
fn C.LAPACKE_zgebak(matrix_layout int, job u8, side u8, n int, ilo int, ihi int, scale &f64, m int, v voidptr, ldv int) int

fn C.LAPACKE_sgehrd(matrix_layout int, n int, ilo int, ihi int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_cgehrd(matrix_layout int, n int, ilo int, ihi int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zgehrd(matrix_layout int, n int, ilo int, ihi int, a voidptr, lda int, tau voidptr) int

fn C.LAPACKE_sorghr(matrix_layout int, n int, ilo int, ihi int, a &f32, lda int, tau &f32) int
fn C.LAPACKE_dorghr(matrix_layout int, n int, ilo int, ihi int, a &f64, lda int, tau &f64) int
fn C.LAPACKE_cunghr(matrix_layout int, n int, ilo int, ihi int, a voidptr, lda int, tau voidptr) int
fn C.LAPACKE_zunghr(matrix_layout int, n int, ilo int, ihi int, a voidptr, lda int, tau voidptr) int

// Band matrix solvers
fn C.LAPACKE_sgbsv(matrix_layout int, n int, kl int, ku int, nrhs int, ab &f32, ldab int, ipiv &int, b &f32, ldb int) int
fn C.LAPACKE_dgbsv(matrix_layout int, n int, kl int, ku int, nrhs int, ab &f64, ldab int, ipiv &int, b &f64, ldb int) int
fn C.LAPACKE_cgbsv(matrix_layout int, n int, kl int, ku int, nrhs int, ab voidptr, ldab int, ipiv &int, b voidptr, ldb int) int
fn C.LAPACKE_zgbsv(matrix_layout int, n int, kl int, ku int, nrhs int, ab voidptr, ldab int, ipiv &int, b voidptr, ldb int) int

fn C.LAPACKE_sgbtrf(matrix_layout int, m int, n int, kl int, ku int, ab &f32, ldab int, ipiv &int) int
fn C.LAPACKE_dgbtrf(matrix_layout int, m int, n int, kl int, ku int, ab &f64, ldab int, ipiv &int) int
fn C.LAPACKE_cgbtrf(matrix_layout int, m int, n int, kl int, ku int, ab voidptr, ldab int, ipiv &int) int
fn C.LAPACKE_zgbtrf(matrix_layout int, m int, n int, kl int, ku int, ab voidptr, ldab int, ipiv &int) int

fn C.LAPACKE_sgbtrs(matrix_layout int, trans u8, n int, kl int, ku int, nrhs int, ab &f32, ldab int, ipiv &int, b &f32, ldb int) int
fn C.LAPACKE_dgbtrs(matrix_layout int, trans u8, n int, kl int, ku int, nrhs int, ab &f64, ldab int, ipiv &int, b &f64, ldb int) int
fn C.LAPACKE_cgbtrs(matrix_layout int, trans u8, n int, kl int, ku int, nrhs int, ab voidptr, ldab int, ipiv &int, b voidptr, ldb int) int
fn C.LAPACKE_zgbtrs(matrix_layout int, trans u8, n int, kl int, ku int, nrhs int, ab voidptr, ldab int, ipiv &int, b voidptr, ldb int) int

// Positive definite band systems
fn C.LAPACKE_spbsv(matrix_layout int, uplo u8, n int, kd int, nrhs int, ab &f32, ldab int, b &f32, ldb int) int
fn C.LAPACKE_dpbsv(matrix_layout int, uplo u8, n int, kd int, nrhs int, ab &f64, ldab int, b &f64, ldb int) int
fn C.LAPACKE_cpbsv(matrix_layout int, uplo u8, n int, kd int, nrhs int, ab voidptr, ldab int, b voidptr, ldb int) int
fn C.LAPACKE_zpbsv(matrix_layout int, uplo u8, n int, kd int, nrhs int, ab voidptr, ldab int, b voidptr, ldb int) int

fn C.LAPACKE_spbtrf(matrix_layout int, uplo u8, n int, kd int, ab &f32, ldab int) int
fn C.LAPACKE_dpbtrf(matrix_layout int, uplo u8, n int, kd int, ab &f64, ldab int) int
fn C.LAPACKE_cpbtrf(matrix_layout int, uplo u8, n int, kd int, ab voidptr, ldab int) int
fn C.LAPACKE_zpbtrf(matrix_layout int, uplo u8, n int, kd int, ab voidptr, ldab int) int

// Tridiagonal systems
fn C.LAPACKE_sgtsv(matrix_layout int, n int, nrhs int, dl &f32, d &f32, du &f32, b &f32, ldb int) int
fn C.LAPACKE_dgtsv(matrix_layout int, n int, nrhs int, dl &f64, d &f64, du &f64, b &f64, ldb int) int
fn C.LAPACKE_cgtsv(matrix_layout int, n int, nrhs int, dl voidptr, d voidptr, du voidptr, b voidptr, ldb int) int
fn C.LAPACKE_zgtsv(matrix_layout int, n int, nrhs int, dl voidptr, d voidptr, du voidptr, b voidptr, ldb int) int

// Additional matrix functions
fn C.LAPACKE_slansy(matrix_layout int, norm u8, uplo u8, n int, a &f32, lda int) f32
fn C.LAPACKE_dlansy(matrix_layout int, norm u8, uplo u8, n int, a &f64, lda int) f64
fn C.LAPACKE_clanhe(matrix_layout int, norm u8, uplo u8, n int, a voidptr, lda int) f32
fn C.LAPACKE_zlanhe(matrix_layout int, norm u8, uplo u8, n int, a voidptr, lda int) f64

fn C.LAPACKE_slange(matrix_layout int, norm u8, m int, n int, a &f32, lda int) f32
fn C.LAPACKE_dlange(matrix_layout int, norm u8, m int, n int, a &f64, lda int) f64
fn C.LAPACKE_clange(matrix_layout int, norm u8, m int, n int, a voidptr, lda int) f32
fn C.LAPACKE_zlange(matrix_layout int, norm u8, m int, n int, a voidptr, lda int) f64

// ========================================
// V WRAPPER FUNCTIONS
// ========================================

fn lapacke_pivots_to_i32(ipiv []int) []i32 {
	mut pivots := []i32{len: ipiv.len}
	for i, pivot in ipiv {
		pivots[i] = i32(pivot)
	}
	return pivots
}

fn lapacke_pivots_to_int(pivots []i32, mut ipiv []int, count int) {
	for i in 0 .. count {
		ipiv[i] = int(pivots[i])
	}
}

// dgesv - Direct wrapper for LAPACKE_dgesv (flat array interface)

// dgesv exposes this operation as part of the public API.

// dgesv exposes this operation as part of the public API.
@[inline]
pub fn dgesv(n int, nrhs int, mut a []f64, lda int, mut ipiv []int, mut b []f64, ldb int) int {
	if ipiv.len < n {
		panic('lapack: bad length of ipiv')
	}
	mut c_ipiv := lapacke_pivots_to_i32(ipiv)
	status := unsafe {
		C.LAPACKE_dgesv(int(blas.MemoryLayout.row_major), n, nrhs, &a[0], lda, &c_ipiv[0],
			&b[0], ldb)
	}
	if status >= 0 {
		lapacke_pivots_to_int(c_ipiv, mut ipiv, n)
	}
	return status
}

// dgesvd - Direct wrapper for LAPACKE_dgesvd (flat array interface)

// dgesvd exposes this operation as part of the public API.

// dgesvd exposes this operation as part of the public API.
@[inline]
pub fn dgesvd(jobu SVDJob, jobvt SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, superb []f64) int {
	unsafe {
		return C.LAPACKE_dgesvd(int(blas.MemoryLayout.row_major), u8(jobu), u8(jobvt), m, n, &a[0],
			lda, &s[0], &u[0], ldu, &vt[0], ldvt, &superb[0])
	}
}

// dgesdd - Direct wrapper for LAPACKE_dgesdd (flat array interface)

// dgesdd computes the SVD of a real m×n matrix using divide and conquer.
pub fn dgesdd(jobz SVDJob, m int, n int, mut a []f64, lda int, s []f64, mut u []f64, ldu int, mut vt []f64, ldvt int) int {
	if m >= 0 && n >= 0 && (m == 0 || n == 0) {
		return 0
	}
	// Reference LAPACK's LAPACKE_dgesdd_work checks `ldvt < n` in
	// LAPACK_ROW_MAJOR even when `jobz == .svd_none` or `jobz == .svd_overwrite && m < n`
	// (where `vt` is unused), and always copies `a_t` back into `a`. Clone `a`
	// unless `.svd_overwrite` is explicitly requested so input `a` stays unchanged.
	mut a_work := if jobz == .svd_overwrite { []f64{} } else { a.clone() }
	effective_ldvt := if (jobz == .svd_none || (jobz == .svd_overwrite && m < n)) && ldvt < n
		&& n > 0 {
		n
	} else {
		ldvt
	}
	unsafe {
		a_ptr := if jobz == .svd_overwrite {
			if a.len > 0 { &a[0] } else { nil }
		} else {
			if a_work.len > 0 { &a_work[0] } else { nil }
		}
		return C.LAPACKE_dgesdd(int(blas.MemoryLayout.row_major), u8(jobz), m, n, a_ptr,
			lda, &s[0], &u[0], ldu, &vt[0], effective_ldvt)
	}
}

// dpotrf - Direct wrapper for LAPACKE_dpotrf (flat array interface)

// dpotrf exposes this operation as part of the public API.

// dpotrf exposes this operation as part of the public API.
@[inline]
pub fn dpotrf(uplo blas.Uplo, n int, mut a []f64, lda int) int {
	uplo_char := match uplo {
		.upper { u8(`U`) }
		.lower { u8(`L`) }
		else { u8(`U`) }
	}

	unsafe {
		return C.LAPACKE_dpotrf(int(blas.MemoryLayout.row_major), uplo_char, n, &a[0], lda)
	}
}

// dgeev - Direct wrapper for LAPACKE_dgeev (flat array interface)

// dgeev exposes this operation as part of the public API.

// dgeev exposes this operation as part of the public API.
@[inline]
pub fn dgeev(jobvl LeftEigenVectorsJob, jobvr RightEigenVectorsJob, n int, mut a []f64, lda int, mut wr []f64, mut wi []f64, mut vl []f64, ldvl int, mut vr []f64, ldvr int) int {
	unsafe {
		return C.LAPACKE_dgeev(int(blas.MemoryLayout.row_major), u8(jobvl), u8(jobvr), n, &a[0],
			lda, &wr[0], &wi[0], &vl[0], ldvl, &vr[0], ldvr)
	}
}

// dsyev - Direct wrapper for LAPACKE_dsyev (flat array interface)

// dsyev exposes this operation as part of the public API.

// dsyev exposes this operation as part of the public API.
@[inline]
pub fn dsyev(jobz EigenVectorsJob, uplo blas.Uplo, n int, mut a []f64, lda int, mut w []f64) int {
	jobz_char := match jobz {
		.ev_compute { u8(`V`) }
		.ev_none { u8(`N`) }
	}

	uplo_char := match uplo {
		.upper { u8(`U`) }
		.lower { u8(`L`) }
		else { u8(`U`) }
	}

	unsafe {
		return C.LAPACKE_dsyev(int(blas.MemoryLayout.row_major), jobz_char, uplo_char, n, &a[0],
			lda, &w[0])
	}
}

// dgeqrf - Direct wrapper for LAPACKE_dgeqrf (flat array interface)

// dgeqrf exposes this operation as part of the public API.

// dgeqrf exposes this operation as part of the public API.
@[inline]
pub fn dgeqrf(m int, n int, mut a []f64, lda int, mut tau []f64) int {
	unsafe {
		return C.LAPACKE_dgeqrf(int(blas.MemoryLayout.row_major), m, n, &a[0], lda, &tau[0])
	}
}

// dorgqr - Direct wrapper for LAPACKE_dorgqr (flat array interface)

// dorgqr exposes this operation as part of the public API.

// dorgqr exposes this operation as part of the public API.
@[inline]
pub fn dorgqr(m int, n int, k int, mut a []f64, lda int, tau []f64) int {
	unsafe {
		return C.LAPACKE_dorgqr(int(blas.MemoryLayout.row_major), m, n, k, &a[0], lda, &tau[0])
	}
}

// dgetrf - Direct wrapper for LAPACKE_dgetrf (flat array interface)

// dgetrf exposes this operation as part of the public API.

// dgetrf exposes this operation as part of the public API.
@[inline]
pub fn dgetrf(m int, n int, mut a []f64, lda int, mut ipiv []int) int {
	pivot_count := if m < n { m } else { n }
	if ipiv.len != pivot_count {
		panic('lapack: bad length of ipiv')
	}
	mut c_ipiv := lapacke_pivots_to_i32(ipiv)
	status := unsafe {
		C.LAPACKE_dgetrf(int(blas.MemoryLayout.row_major), m, n, &a[0], lda, &c_ipiv[0])
	}
	if status >= 0 {
		lapacke_pivots_to_int(c_ipiv, mut ipiv, if m < n { m } else { n })
	}
	return status
}

$if !macos {
	// dlange keeps the public matrix-norm API available in LAPACKE builds.
	pub fn dlange(norm rune, m int, n int, a []f64, lda int, work []f64) f64 {
		if m < 0 || n < 0 {
			panic('dlange: matrix dimensions cannot be negative')
		}
		if m == 0 || n == 0 {
			return 0.0
		}
		if norm !in [`M`, `1`, `O`, `I`, `F`, `E`] {
			panic('dlange: invalid norm')
		}
		if lda < n || a.len < (m - 1) * lda + n {
			panic('dlange: invalid matrix dimensions or buffer length')
		}
		return C.LAPACKE_dlange(int(blas.MemoryLayout.row_major), u8(norm), m, n, &a[0], lda)
	}
}

// dgetri - Direct wrapper for LAPACKE_dgetri (flat array interface)

// dgetri exposes this operation as part of the public API.

// dgetri exposes this operation as part of the public API.
@[inline]
pub fn dgetri(n int, mut a []f64, lda int, mut ipiv []int) int {
	if ipiv.len != n {
		panic('lapack: bad length of ipiv')
	}
	c_ipiv := lapacke_pivots_to_i32(ipiv)
	return unsafe {
		C.LAPACKE_dgetri(int(blas.MemoryLayout.row_major), n, &a[0], lda, &c_ipiv[0])
	}
}
