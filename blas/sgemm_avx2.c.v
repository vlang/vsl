module blas

import math
import runtime
import sync

#flag @VMODROOT/sgemm_avx2.c

fn C.vsl_blas_sgemm_avx2(a_trans int, b_trans int, m int, n int, k int, alpha f32, a &f32, lda int, b &f32, ldb int, beta f32, c &f32, ldc int)

const sgemm_avx2_parallel_threshold = u64(8_000_000)

fn sgemm_avx2_dispatch(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f32, a []f32, lda int, b []f32, ldb int, beta f32, mut c []f32, ldc int) bool {
	if C.vsl_blas_avx2_fma_supported() == 0 {
		return false
	}
	if sgemm_validate_and_trivial(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb,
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
	if max_jobs > 1 && row_blocks >= 2 && flops_work >= sgemm_avx2_parallel_threshold {
		worker_count := math.min(max_jobs, row_blocks)
		mut wg := sync.new_waitgroup()
		wg.add(worker_count - 1)
		for worker_idx in 1 .. worker_count {
			row_start := int(((i64(worker_idx) * i64(row_blocks)) / i64(worker_count)) * 6)
			row_end := int(math.min(i64(m), ((i64(worker_idx + 1) * i64(row_blocks)) / i64(worker_count)) * 6))
			go fn (row_start int, row_end int, a_trans bool, a_trans_flag int, b_trans_flag int, n int, k int, alpha f32, a []f32, lda int, b []f32, ldb int, beta f32, mut c []f32, ldc int, mut wg sync.WaitGroup) {
				defer {
					wg.done()
				}
				a_offset := if a_trans { row_start } else { row_start * lda }
				c_offset := row_start * ldc
				unsafe {
					C.vsl_blas_sgemm_avx2(a_trans_flag, b_trans_flag, row_end - row_start, n, k,
						alpha, &a[a_offset], lda, &b[0], ldb, beta, &c[c_offset], ldc)
				}
			}(row_start, row_end, a_trans, a_trans_flag, b_trans_flag, n, k, alpha, a, lda, b,
				ldb, beta, mut c, ldc, mut wg)
		}
		row0_end := math.min(m, (row_blocks / worker_count) * 6)
		unsafe {
			C.vsl_blas_sgemm_avx2(a_trans_flag, b_trans_flag, row0_end, n, k, alpha, &a[0], lda,
				&b[0], ldb, beta, &c[0], ldc)
		}
		wg.wait()
		return true
	}
	col_blocks := (n + 15) / 16
	if max_jobs > 1 && row_blocks < 2 && col_blocks >= 2
		&& flops_work >= sgemm_avx2_parallel_threshold {
		worker_count := math.min(max_jobs, col_blocks)
		mut wg := sync.new_waitgroup()
		wg.add(worker_count - 1)
		for worker_idx in 1 .. worker_count {
			col_start := int(((i64(worker_idx) * i64(col_blocks)) / i64(worker_count)) * 16)
			col_end := int(math.min(i64(n), ((i64(worker_idx + 1) * i64(col_blocks)) / i64(worker_count)) * 16))
			go fn (col_start int, col_end int, b_trans bool, a_trans_flag int, b_trans_flag int, m int, k int, alpha f32, a []f32, lda int, b []f32, ldb int, beta f32, mut c []f32, ldc int, mut wg sync.WaitGroup) {
				defer {
					wg.done()
				}
				b_offset := if b_trans { col_start * ldb } else { col_start }
				c_offset := col_start
				unsafe {
					C.vsl_blas_sgemm_avx2(a_trans_flag, b_trans_flag, m, col_end - col_start, k,
						alpha, &a[0], lda, &b[b_offset], ldb, beta, &c[c_offset], ldc)
				}
			}(col_start, col_end, b_trans, a_trans_flag, b_trans_flag, m, k, alpha, a, lda, b,
				ldb, beta, mut c, ldc, mut wg)
		}
		col0_end := math.min(n, (col_blocks / worker_count) * 16)
		unsafe {
			C.vsl_blas_sgemm_avx2(a_trans_flag, b_trans_flag, m, col0_end, k, alpha, &a[0], lda,
				&b[0], ldb, beta, &c[0], ldc)
		}
		wg.wait()
		return true
	}
	unsafe {
		C.vsl_blas_sgemm_avx2(a_trans_flag, b_trans_flag, m, n, k, alpha, &a[0], lda, &b[0],
			ldb, beta, &c[0], ldc)
	}
	return true
}
