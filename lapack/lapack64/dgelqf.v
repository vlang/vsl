module lapack64

import math

// dgelqf computes the LQ factorization of the m×n matrix A. See the
// documentation for dgelq2 for a description of the parameters at entry and
// exit.
//
// A is stored row-major with leading dimension lda (lda >= max(1,n)),
// matching dgeqrf. work is temporary storage, and lwork specifies the usable
// memory length. The length of work must be at least max(1, lwork) and lwork
// must be -1 or at least m, otherwise this function will panic. If lwork == -1,
// instead of performing dgelqf, the optimal work length is stored in work[0].
//
// tau must have length min(m,n), and this function will panic otherwise.
//
// The current implementation is unblocked: it delegates to dgelq2. The blocked
// algorithm (dlarft/dlarfb) is planned follow-up work.
pub fn dgelqf(m int, n int, mut a []f64, lda int, mut tau []f64, mut work []f64, lwork int) {
	if m < 0 {
		panic(m_lt0)
	}
	if n < 0 {
		panic(n_lt0)
	}
	if lda < math.max(1, n) {
		panic(bad_ld_a)
	}
	if lwork < math.max(1, m) && lwork != -1 {
		panic(bad_l_work)
	}
	if work.len < math.max(1, lwork) {
		panic(short_work)
	}

	k := math.min(m, n)
	if k == 0 {
		work[0] = 1.0
		return
	}
	if lwork == -1 {
		work[0] = f64(m)
		return
	}
	if a.len < (m - 1) * lda + n {
		panic(short_a)
	}
	if tau.len != k {
		panic(bad_len_tau)
	}

	dgelq2(m, n, mut a, lda, mut tau, mut work)
	work[0] = f64(m)
}
