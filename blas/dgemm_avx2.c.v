module blas

import math
import runtime
import sync
import vsl.blas.blas64

#flag @VMODROOT/dgemm_avx2.c

fn C.vsl_blas_dgemm_avx2(a_trans int, b_trans int, m int, n int, k int, alpha f64, a &f64, lda int, b &f64, ldb int, beta f64, c &f64, ldc int)

const dgemm_avx2_parallel_threshold = u64(4_000_000)

fn dgemm_validate_and_trivial(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int) bool {
	if m < 0 {
		panic(blas64.mlt0)
	}
	if n < 0 {
		panic(blas64.nlt0)
	}
	if k < 0 {
		panic(blas64.klt0)
	}
	a_trans := trans_a == .trans || trans_a == .conj_trans
	if a_trans {
		if lda < math.max(1, m) {
			panic(blas64.bad_ld_a)
		}
	} else {
		if lda < math.max(1, k) {
			panic(blas64.bad_ld_a)
		}
	}
	b_trans := trans_b == .trans || trans_b == .conj_trans
	if b_trans {
		if ldb < math.max(1, k) {
			panic(blas64.bad_ld_b)
		}
	} else {
		if ldb < math.max(1, n) {
			panic(blas64.bad_ld_b)
		}
	}
	if ldc < math.max(1, n) {
		panic(blas64.bad_ld_c)
	}
	if m == 0 || n == 0 {
		return true
	}
	if m > 1 && m - 1 > (max_int - n) / ldc {
		panic('dgemm: dimensions overflow')
	}
	if a_trans {
		if k > 1 && lda > (max_int - m) / (k - 1) {
			panic('dgemm: dimensions overflow')
		}
	} else if m > 1 && lda > (max_int - k) / (m - 1) {
		panic('dgemm: dimensions overflow')
	}
	if b_trans {
		if n > 1 && ldb > (max_int - k) / (n - 1) {
			panic('dgemm: dimensions overflow')
		}
	} else if k > 1 && ldb > (max_int - n) / (k - 1) {
		panic('dgemm: dimensions overflow')
	}
	a_required := if a_trans { (k - 1) * lda + m } else { (m - 1) * lda + k }
	b_required := if b_trans { (n - 1) * ldb + k } else { (k - 1) * ldb + n }
	c_required := (m - 1) * ldc + n
	if a.len < a_required {
		panic(blas64.short_a)
	}
	if b.len < b_required {
		panic(blas64.short_b)
	}
	if c.len < c_required {
		panic(blas64.short_c)
	}
	if (alpha == 0 || k == 0) && beta == 1 {
		return true
	}
	if alpha == 0 || k == 0 {
		for i in 0 .. m {
			row_off := i * ldc
			for j in 0 .. n {
				c_index := row_off + j
				if beta == 0 {
					c[c_index] = 0
				} else {
					c[c_index] *= beta
				}
			}
		}
		return true
	}
	return false
}

fn dgemm_avx2_dispatch(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int) bool {
	if C.vsl_blas_avx2_fma_supported() == 0 {
		return false
	}
	if dgemm_validate_and_trivial(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb,
		beta, mut c, ldc) {
		return true
	}
	a_trans := trans_a == .trans || trans_a == .conj_trans
	b_trans := trans_b == .trans || trans_b == .conj_trans
	a_trans_flag := if a_trans { 1 } else { 0 }
	b_trans_flag := if b_trans { 1 } else { 0 }
	max_jobs := runtime.nr_jobs()
	flops_work := u64(m) * u64(n) * u64(k)
	row_blocks := (m + 5) / 6
	if max_jobs > 1 && row_blocks >= 2 && flops_work >= dgemm_avx2_parallel_threshold {
		worker_count := math.min(max_jobs, row_blocks)
		mut wg := sync.new_waitgroup()
		wg.add(worker_count - 1)
		for worker_idx in 1 .. worker_count {
			row_start := int(((i64(worker_idx) * i64(row_blocks)) / i64(worker_count)) * 6)
			row_end := int(math.min(i64(m), ((i64(worker_idx + 1) * i64(row_blocks)) / i64(worker_count)) * 6))
			go fn (row_start int, row_end int, a_trans bool, a_trans_flag int, b_trans_flag int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int, mut wg sync.WaitGroup) {
				defer {
					wg.done()
				}
				a_offset := if a_trans { row_start } else { row_start * lda }
				c_offset := row_start * ldc
				unsafe {
					C.vsl_blas_dgemm_avx2(a_trans_flag, b_trans_flag, row_end - row_start, n, k,
						alpha, &a[a_offset], lda, &b[0], ldb, beta, &c[c_offset], ldc)
				}
			}(row_start, row_end, a_trans, a_trans_flag, b_trans_flag, n, k, alpha, a, lda, b,
				ldb, beta, mut c, ldc, mut wg)
		}
		row0_end := math.min(m, (row_blocks / worker_count) * 6)
		unsafe {
			C.vsl_blas_dgemm_avx2(a_trans_flag, b_trans_flag, row0_end, n, k, alpha, &a[0], lda,
				&b[0], ldb, beta, &c[0], ldc)
		}
		wg.wait()
		return true
	}
	col_blocks := (n + 7) / 8
	if max_jobs > 1 && row_blocks < 2 && col_blocks >= 2
		&& flops_work >= dgemm_avx2_parallel_threshold {
		worker_count := math.min(max_jobs, col_blocks)
		mut wg := sync.new_waitgroup()
		wg.add(worker_count - 1)
		for worker_idx in 1 .. worker_count {
			col_start := int(((i64(worker_idx) * i64(col_blocks)) / i64(worker_count)) * 8)
			col_end := int(math.min(i64(n), ((i64(worker_idx + 1) * i64(col_blocks)) / i64(worker_count)) * 8))
			go fn (col_start int, col_end int, b_trans bool, a_trans_flag int, b_trans_flag int, m int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, mut c []f64, ldc int, mut wg sync.WaitGroup) {
				defer {
					wg.done()
				}
				b_offset := if b_trans { col_start * ldb } else { col_start }
				c_offset := col_start
				unsafe {
					C.vsl_blas_dgemm_avx2(a_trans_flag, b_trans_flag, m, col_end - col_start, k,
						alpha, &a[0], lda, &b[b_offset], ldb, beta, &c[c_offset], ldc)
				}
			}(col_start, col_end, b_trans, a_trans_flag, b_trans_flag, m, k, alpha, a, lda, b,
				ldb, beta, mut c, ldc, mut wg)
		}
		col0_end := math.min(n, (col_blocks / worker_count) * 8)
		unsafe {
			C.vsl_blas_dgemm_avx2(a_trans_flag, b_trans_flag, m, col0_end, k, alpha, &a[0], lda,
				&b[0], ldb, beta, &c[0], ldc)
		}
		wg.wait()
		return true
	}
	unsafe {
		C.vsl_blas_dgemm_avx2(a_trans_flag, b_trans_flag, m, n, k, alpha, &a[0], lda, &b[0],
			ldb, beta, &c[0], ldc)
	}
	return true
}
