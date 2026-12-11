#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

#if (defined(__GNUC__) || defined(__clang__)) && !defined(__TINYC__) \
	&& (defined(__x86_64__) || defined(__i386__))
#include <immintrin.h>
#define VSL_DGEMM_HAS_AVX2_FMA 1
#endif

#define VSL_DGEMM_MR 6
#define VSL_DGEMM_NR 8
#define VSL_DGEMM_KC 256
#define VSL_DGEMM_MC 72
#define VSL_DGEMM_NC 512
#define VSL_DGEMM_STACK_DOUBLES 2048
#define VSL_DGEMM_POOL_SLOTS 32

#if defined(VSL_DGEMM_HAS_AVX2_FMA)

typedef struct {
	void *raw_ptr;
	double *aligned_ptr;
	size_t cap_doubles;
	int in_use;
} vsl_dgemm_ws_slot;

static vsl_dgemm_ws_slot vsl_dgemm_pool[VSL_DGEMM_POOL_SLOTS];

// Allocates `doubles` doubles plus 64 bytes of alignment slack with overflow check.
static void *vsl_dgemm_alloc_raw(size_t doubles) {
	if (doubles > (SIZE_MAX - 64u) / sizeof(double)) {
		return NULL;
	}
	return malloc(doubles * sizeof(double) + 64u); // DevSkim: ignore DS161085 (size checked above)
}

static double *vsl_dgemm_acquire_ws(size_t needed_doubles, int *out_slot, void **out_raw) {
	*out_slot = -1;
	*out_raw = NULL;
	for (int s = 0; s < VSL_DGEMM_POOL_SLOTS; ++s) {
		if (__atomic_exchange_n(&vsl_dgemm_pool[s].in_use, 1, __ATOMIC_ACQUIRE) == 0) {
			if (vsl_dgemm_pool[s].cap_doubles < needed_doubles) {
				size_t std_cap = (size_t)VSL_DGEMM_MC * (size_t)VSL_DGEMM_KC + 8u
					+ (size_t)VSL_DGEMM_KC * (size_t)VSL_DGEMM_NC;
				size_t alloc_doubles = needed_doubles > std_cap ? needed_doubles : std_cap;
				void *new_raw = vsl_dgemm_alloc_raw(alloc_doubles);
				if (!new_raw) {
					__atomic_store_n(&vsl_dgemm_pool[s].in_use, 0, __ATOMIC_RELEASE);
					return NULL;
				}
				free(vsl_dgemm_pool[s].raw_ptr);
				vsl_dgemm_pool[s].raw_ptr = new_raw;
				vsl_dgemm_pool[s].aligned_ptr =
					(double *)(((uintptr_t)new_raw + 63u) & ~(uintptr_t)63u);
				vsl_dgemm_pool[s].cap_doubles = alloc_doubles;
			}
			*out_slot = s;
			return vsl_dgemm_pool[s].aligned_ptr;
		}
	}
	void *raw = vsl_dgemm_alloc_raw(needed_doubles);
	if (!raw) {
		return NULL;
	}
	*out_raw = raw;
	return (double *)(((uintptr_t)raw + 63u) & ~(uintptr_t)63u);
}

static void vsl_dgemm_release_ws(int slot, void *raw) {
	if (slot >= 0) {
		__atomic_store_n(&vsl_dgemm_pool[slot].in_use, 0, __ATOMIC_RELEASE);
	} else if (raw != NULL) {
		free(raw);
	}
}

__attribute__((target("avx2,fma")))
static inline void vsl_transpose_4x4_pd_store(const double *r0, const double *r1,
	const double *r2, const double *r3, double *dst, int dst_stride) {
	__m256d row0 = _mm256_loadu_pd(r0);
	__m256d row1 = _mm256_loadu_pd(r1);
	__m256d row2 = _mm256_loadu_pd(r2);
	__m256d row3 = _mm256_loadu_pd(r3);

	__m256d t0 = _mm256_unpacklo_pd(row0, row1);
	__m256d t1 = _mm256_unpackhi_pd(row0, row1);
	__m256d t2 = _mm256_unpacklo_pd(row2, row3);
	__m256d t3 = _mm256_unpackhi_pd(row2, row3);

	_mm256_store_pd(dst + 0 * dst_stride, _mm256_permute2f128_pd(t0, t2, 0x20));
	_mm256_store_pd(dst + 1 * dst_stride, _mm256_permute2f128_pd(t1, t3, 0x20));
	_mm256_store_pd(dst + 2 * dst_stride, _mm256_permute2f128_pd(t0, t2, 0x31));
	_mm256_store_pd(dst + 3 * dst_stride, _mm256_permute2f128_pd(t1, t3, 0x31));
}

__attribute__((target("avx2,fma")))
static void vsl_dgemm_pack_a_panel(int a_trans, int mb, int kb, const double *a, int lda,
	double *ap) {
	int ir = 0;
	for (; ir + VSL_DGEMM_MR <= mb; ir += VSL_DGEMM_MR) {
		if (a_trans) {
			const double *col = a + ir;
			for (int p = 0; p < kb; ++p) {
				const double *src = col + (size_t)p * (size_t)lda;
				ap[0] = src[0];
				ap[1] = src[1];
				ap[2] = src[2];
				ap[3] = src[3];
				ap[4] = src[4];
				ap[5] = src[5];
				ap += VSL_DGEMM_MR;
			}
		} else {
			const double *r0 = a + (size_t)ir * (size_t)lda;
			const double *r1 = r0 + lda;
			const double *r2 = r1 + lda;
			const double *r3 = r2 + lda;
			const double *r4 = r3 + lda;
			const double *r5 = r4 + lda;
			int p = 0;
			for (; p + 4 <= kb; p += 4) {
				double a00 = r0[p], a10 = r1[p], a20 = r2[p], a30 = r3[p], a40 = r4[p],
					   a50 = r5[p];
				double a01 = r0[p + 1], a11 = r1[p + 1], a21 = r2[p + 1], a31 = r3[p + 1],
					   a41 = r4[p + 1], a51 = r5[p + 1];
				double a02 = r0[p + 2], a12 = r1[p + 2], a22 = r2[p + 2], a32 = r3[p + 2],
					   a42 = r4[p + 2], a52 = r5[p + 2];
				double a03 = r0[p + 3], a13 = r1[p + 3], a23 = r2[p + 3], a33 = r3[p + 3],
					   a43 = r4[p + 3], a53 = r5[p + 3];
				ap[0] = a00;
				ap[1] = a10;
				ap[2] = a20;
				ap[3] = a30;
				ap[4] = a40;
				ap[5] = a50;
				ap[6] = a01;
				ap[7] = a11;
				ap[8] = a21;
				ap[9] = a31;
				ap[10] = a41;
				ap[11] = a51;
				ap[12] = a02;
				ap[13] = a12;
				ap[14] = a22;
				ap[15] = a32;
				ap[16] = a42;
				ap[17] = a52;
				ap[18] = a03;
				ap[19] = a13;
				ap[20] = a23;
				ap[21] = a33;
				ap[22] = a43;
				ap[23] = a53;
				ap += 24;
			}
			for (; p < kb; ++p) {
				ap[0] = r0[p];
				ap[1] = r1[p];
				ap[2] = r2[p];
				ap[3] = r3[p];
				ap[4] = r4[p];
				ap[5] = r5[p];
				ap += VSL_DGEMM_MR;
			}
		}
	}
	if (ir < mb) {
		int ib = mb - ir;
		for (int p = 0; p < kb; ++p) {
			if (a_trans) {
				const double *src = a + (size_t)p * (size_t)lda + ir;
				for (int ii = 0; ii < ib; ++ii) {
					ap[ii] = src[ii];
				}
			} else {
				for (int ii = 0; ii < ib; ++ii) {
					ap[ii] = a[(size_t)(ir + ii) * (size_t)lda + p];
				}
			}
			for (int ii = ib; ii < VSL_DGEMM_MR; ++ii) {
				ap[ii] = 0.0;
			}
			ap += VSL_DGEMM_MR;
		}
	}
}

__attribute__((target("avx2,fma")))
static void vsl_dgemm_pack_b_panel(int b_trans, int kb, int nb, const double *b, int ldb,
	double *bp) {
	int jr = 0;
	for (; jr + VSL_DGEMM_NR <= nb; jr += VSL_DGEMM_NR) {
		if (!b_trans) {
			for (int p = 0; p < kb; ++p) {
				const double *src = b + (size_t)p * (size_t)ldb + jr;
				__m256d v0 = _mm256_loadu_pd(src);
				__m256d v1 = _mm256_loadu_pd(src + 4);
				_mm256_store_pd(bp, v0);
				_mm256_store_pd(bp + 4, v1);
				bp += VSL_DGEMM_NR;
			}
		} else {
			const double *r0 = b + (size_t)(jr + 0) * (size_t)ldb;
			const double *r1 = r0 + ldb;
			const double *r2 = r1 + ldb;
			const double *r3 = r2 + ldb;
			const double *r4 = r3 + ldb;
			const double *r5 = r4 + ldb;
			const double *r6 = r5 + ldb;
			const double *r7 = r6 + ldb;
			int p = 0;
			for (; p + 4 <= kb; p += 4) {
				vsl_transpose_4x4_pd_store(r0 + p, r1 + p, r2 + p, r3 + p, bp, VSL_DGEMM_NR);
				vsl_transpose_4x4_pd_store(r4 + p, r5 + p, r6 + p, r7 + p, bp + 4, VSL_DGEMM_NR);
				bp += 4 * VSL_DGEMM_NR;
			}
			for (; p < kb; ++p) {
				bp[0] = r0[p];
				bp[1] = r1[p];
				bp[2] = r2[p];
				bp[3] = r3[p];
				bp[4] = r4[p];
				bp[5] = r5[p];
				bp[6] = r6[p];
				bp[7] = r7[p];
				bp += VSL_DGEMM_NR;
			}
		}
	}
	if (jr < nb) {
		int jb = nb - jr;
		for (int p = 0; p < kb; ++p) {
			if (!b_trans) {
				const double *src = b + (size_t)p * (size_t)ldb + jr;
				for (int jj = 0; jj < jb; ++jj) {
					bp[jj] = src[jj];
				}
			} else {
				for (int jj = 0; jj < jb; ++jj) {
					bp[jj] = b[(size_t)(jr + jj) * (size_t)ldb + p];
				}
			}
			for (int jj = jb; jj < VSL_DGEMM_NR; ++jj) {
				bp[jj] = 0.0;
			}
			bp += VSL_DGEMM_NR;
		}
	}
}

#define VSL_DGEMM_FMA_STEP(ap_off, bp_off)               \
	do {                                                 \
		b0 = _mm256_load_pd(bp + (bp_off));              \
		b1 = _mm256_load_pd(bp + (bp_off) + 4);          \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 0);     \
		c00 = _mm256_fmadd_pd(a0, b0, c00);              \
		c01 = _mm256_fmadd_pd(a0, b1, c01);              \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 1);     \
		c10 = _mm256_fmadd_pd(a0, b0, c10);              \
		c11 = _mm256_fmadd_pd(a0, b1, c11);              \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 2);     \
		c20 = _mm256_fmadd_pd(a0, b0, c20);              \
		c21 = _mm256_fmadd_pd(a0, b1, c21);              \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 3);     \
		c30 = _mm256_fmadd_pd(a0, b0, c30);              \
		c31 = _mm256_fmadd_pd(a0, b1, c31);              \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 4);     \
		c40 = _mm256_fmadd_pd(a0, b0, c40);              \
		c41 = _mm256_fmadd_pd(a0, b1, c41);              \
		a0 = _mm256_broadcast_sd(ap + (ap_off) + 5);     \
		c50 = _mm256_fmadd_pd(a0, b0, c50);              \
		c51 = _mm256_fmadd_pd(a0, b1, c51);              \
	} while (0)

__attribute__((noinline, target("avx2,fma")))
static void vsl_dgemm_ukernel_6x8_full(int kb, double alpha, const double * restrict ap,
	const double * restrict bp, double beta_eff, double * restrict c, int ldc) {
	__m256d c00 = _mm256_setzero_pd();
	__m256d c01 = _mm256_setzero_pd();
	__m256d c10 = _mm256_setzero_pd();
	__m256d c11 = _mm256_setzero_pd();
	__m256d c20 = _mm256_setzero_pd();
	__m256d c21 = _mm256_setzero_pd();
	__m256d c30 = _mm256_setzero_pd();
	__m256d c31 = _mm256_setzero_pd();
	__m256d c40 = _mm256_setzero_pd();
	__m256d c41 = _mm256_setzero_pd();
	__m256d c50 = _mm256_setzero_pd();
	__m256d c51 = _mm256_setzero_pd();

	__m256d b0, b1, a0;
	int p = 0;
	for (; p + 4 <= kb; p += 4) {
		_mm_prefetch((const char *)(ap + 48), _MM_HINT_T0);
		_mm_prefetch((const char *)(bp + 64), _MM_HINT_T0);
		VSL_DGEMM_FMA_STEP(0, 0);
		VSL_DGEMM_FMA_STEP(6, 8);
		VSL_DGEMM_FMA_STEP(12, 16);
		VSL_DGEMM_FMA_STEP(18, 24);
		ap += 24;
		bp += 32;
	}
	for (; p < kb; ++p) {
		VSL_DGEMM_FMA_STEP(0, 0);
		ap += 6;
		bp += 8;
	}

	if (alpha != 1.0) {
		__m256d valpha = _mm256_set1_pd(alpha);
		c00 = _mm256_mul_pd(c00, valpha);
		c01 = _mm256_mul_pd(c01, valpha);
		c10 = _mm256_mul_pd(c10, valpha);
		c11 = _mm256_mul_pd(c11, valpha);
		c20 = _mm256_mul_pd(c20, valpha);
		c21 = _mm256_mul_pd(c21, valpha);
		c30 = _mm256_mul_pd(c30, valpha);
		c31 = _mm256_mul_pd(c31, valpha);
		c40 = _mm256_mul_pd(c40, valpha);
		c41 = _mm256_mul_pd(c41, valpha);
		c50 = _mm256_mul_pd(c50, valpha);
		c51 = _mm256_mul_pd(c51, valpha);
	}

	double *cr0 = c;
	double *cr1 = cr0 + ldc;
	double *cr2 = cr1 + ldc;
	double *cr3 = cr2 + ldc;
	double *cr4 = cr3 + ldc;
	double *cr5 = cr4 + ldc;
	if (beta_eff == 0.0) {
		_mm256_storeu_pd(cr0, c00);
		_mm256_storeu_pd(cr0 + 4, c01);
		_mm256_storeu_pd(cr1, c10);
		_mm256_storeu_pd(cr1 + 4, c11);
		_mm256_storeu_pd(cr2, c20);
		_mm256_storeu_pd(cr2 + 4, c21);
		_mm256_storeu_pd(cr3, c30);
		_mm256_storeu_pd(cr3 + 4, c31);
		_mm256_storeu_pd(cr4, c40);
		_mm256_storeu_pd(cr4 + 4, c41);
		_mm256_storeu_pd(cr5, c50);
		_mm256_storeu_pd(cr5 + 4, c51);
	} else if (beta_eff == 1.0) {
		_mm256_storeu_pd(cr0, _mm256_add_pd(c00, _mm256_loadu_pd(cr0)));
		_mm256_storeu_pd(cr0 + 4, _mm256_add_pd(c01, _mm256_loadu_pd(cr0 + 4)));
		_mm256_storeu_pd(cr1, _mm256_add_pd(c10, _mm256_loadu_pd(cr1)));
		_mm256_storeu_pd(cr1 + 4, _mm256_add_pd(c11, _mm256_loadu_pd(cr1 + 4)));
		_mm256_storeu_pd(cr2, _mm256_add_pd(c20, _mm256_loadu_pd(cr2)));
		_mm256_storeu_pd(cr2 + 4, _mm256_add_pd(c21, _mm256_loadu_pd(cr2 + 4)));
		_mm256_storeu_pd(cr3, _mm256_add_pd(c30, _mm256_loadu_pd(cr3)));
		_mm256_storeu_pd(cr3 + 4, _mm256_add_pd(c31, _mm256_loadu_pd(cr3 + 4)));
		_mm256_storeu_pd(cr4, _mm256_add_pd(c40, _mm256_loadu_pd(cr4)));
		_mm256_storeu_pd(cr4 + 4, _mm256_add_pd(c41, _mm256_loadu_pd(cr4 + 4)));
		_mm256_storeu_pd(cr5, _mm256_add_pd(c50, _mm256_loadu_pd(cr5)));
		_mm256_storeu_pd(cr5 + 4, _mm256_add_pd(c51, _mm256_loadu_pd(cr5 + 4)));
	} else {
		__m256d vbeta = _mm256_set1_pd(beta_eff);
		_mm256_storeu_pd(cr0, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr0), c00));
		_mm256_storeu_pd(cr0 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr0 + 4), c01));
		_mm256_storeu_pd(cr1, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr1), c10));
		_mm256_storeu_pd(cr1 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr1 + 4), c11));
		_mm256_storeu_pd(cr2, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr2), c20));
		_mm256_storeu_pd(cr2 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr2 + 4), c21));
		_mm256_storeu_pd(cr3, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr3), c30));
		_mm256_storeu_pd(cr3 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr3 + 4), c31));
		_mm256_storeu_pd(cr4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr4), c40));
		_mm256_storeu_pd(cr4 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr4 + 4), c41));
		_mm256_storeu_pd(cr5, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr5), c50));
		_mm256_storeu_pd(cr5 + 4, _mm256_fmadd_pd(vbeta, _mm256_loadu_pd(cr5 + 4), c51));
	}
}

__attribute__((noinline, target("avx2,fma")))
static void vsl_dgemm_ukernel_6x8_edge(int kb, int ib, int jb, double alpha,
	const double * restrict ap, const double * restrict bp, double beta_eff, double * restrict c,
	int ldc) {
	__m256d c00 = _mm256_setzero_pd();
	__m256d c01 = _mm256_setzero_pd();
	__m256d c10 = _mm256_setzero_pd();
	__m256d c11 = _mm256_setzero_pd();
	__m256d c20 = _mm256_setzero_pd();
	__m256d c21 = _mm256_setzero_pd();
	__m256d c30 = _mm256_setzero_pd();
	__m256d c31 = _mm256_setzero_pd();
	__m256d c40 = _mm256_setzero_pd();
	__m256d c41 = _mm256_setzero_pd();
	__m256d c50 = _mm256_setzero_pd();
	__m256d c51 = _mm256_setzero_pd();

	__m256d b0, b1, a0;
	int p = 0;
	for (; p + 4 <= kb; p += 4) {
		VSL_DGEMM_FMA_STEP(0, 0);
		VSL_DGEMM_FMA_STEP(6, 8);
		VSL_DGEMM_FMA_STEP(12, 16);
		VSL_DGEMM_FMA_STEP(18, 24);
		ap += 24;
		bp += 32;
	}
	for (; p < kb; ++p) {
		VSL_DGEMM_FMA_STEP(0, 0);
		ap += 6;
		bp += 8;
	}

	if (alpha != 1.0) {
		__m256d valpha = _mm256_set1_pd(alpha);
		c00 = _mm256_mul_pd(c00, valpha);
		c01 = _mm256_mul_pd(c01, valpha);
		c10 = _mm256_mul_pd(c10, valpha);
		c11 = _mm256_mul_pd(c11, valpha);
		c20 = _mm256_mul_pd(c20, valpha);
		c21 = _mm256_mul_pd(c21, valpha);
		c30 = _mm256_mul_pd(c30, valpha);
		c31 = _mm256_mul_pd(c31, valpha);
		c40 = _mm256_mul_pd(c40, valpha);
		c41 = _mm256_mul_pd(c41, valpha);
		c50 = _mm256_mul_pd(c50, valpha);
		c51 = _mm256_mul_pd(c51, valpha);
	}

	__attribute__((aligned(32))) double tmp[VSL_DGEMM_MR][VSL_DGEMM_NR];
	_mm256_store_pd(&tmp[0][0], c00);
	_mm256_store_pd(&tmp[0][4], c01);
	_mm256_store_pd(&tmp[1][0], c10);
	_mm256_store_pd(&tmp[1][4], c11);
	_mm256_store_pd(&tmp[2][0], c20);
	_mm256_store_pd(&tmp[2][4], c21);
	_mm256_store_pd(&tmp[3][0], c30);
	_mm256_store_pd(&tmp[3][4], c31);
	_mm256_store_pd(&tmp[4][0], c40);
	_mm256_store_pd(&tmp[4][4], c41);
	_mm256_store_pd(&tmp[5][0], c50);
	_mm256_store_pd(&tmp[5][4], c51);
	if (beta_eff == 0.0) {
		for (int ii = 0; ii < ib; ++ii) {
			double *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] = tmp[ii][jj];
			}
		}
	} else if (beta_eff == 1.0) {
		for (int ii = 0; ii < ib; ++ii) {
			double *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] += tmp[ii][jj];
			}
		}
	} else {
		for (int ii = 0; ii < ib; ++ii) {
			double *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] = beta_eff * crow[jj] + tmp[ii][jj];
			}
		}
	}
}

#undef VSL_DGEMM_FMA_STEP

__attribute__((target("avx2,fma")))
static void vsl_blas_dgemm_avx2_kernel(int a_trans, int b_trans, int m, int n, int k,
	double alpha, const double *a, int lda, const double *b, int ldb, double beta, double *c,
	int ldc, double *a_packed, double *b_packed) {
	for (int jc = 0; jc < n; jc += VSL_DGEMM_NC) {
		int nb = (n - jc < VSL_DGEMM_NC) ? (n - jc) : VSL_DGEMM_NC;
		for (int pc = 0; pc < k; pc += VSL_DGEMM_KC) {
			int kb = (k - pc < VSL_DGEMM_KC) ? (k - pc) : VSL_DGEMM_KC;
			double beta_eff = (pc == 0) ? beta : 1.0;
			const double *b_src = b_trans ? (b + (size_t)jc * (size_t)ldb + pc)
										  : (b + (size_t)pc * (size_t)ldb + jc);
			vsl_dgemm_pack_b_panel(b_trans, kb, nb, b_src, ldb, b_packed);
			for (int ic = 0; ic < m; ic += VSL_DGEMM_MC) {
				int mb = (m - ic < VSL_DGEMM_MC) ? (m - ic) : VSL_DGEMM_MC;
				const double *a_src = a_trans ? (a + (size_t)pc * (size_t)lda + ic)
											  : (a + (size_t)ic * (size_t)lda + pc);
				vsl_dgemm_pack_a_panel(a_trans, mb, kb, a_src, lda, a_packed);
				for (int jr = 0; jr < nb; jr += VSL_DGEMM_NR) {
					int jb = (nb - jr < VSL_DGEMM_NR) ? (nb - jr) : VSL_DGEMM_NR;
					const double *bp_strip =
						b_packed + (size_t)(jr / VSL_DGEMM_NR) * (size_t)kb * VSL_DGEMM_NR;
					for (int ir = 0; ir < mb; ir += VSL_DGEMM_MR) {
						int ib = (mb - ir < VSL_DGEMM_MR) ? (mb - ir) : VSL_DGEMM_MR;
						const double *ap_strip =
							a_packed + (size_t)(ir / VSL_DGEMM_MR) * (size_t)kb * VSL_DGEMM_MR;
						double *c_tile = c + (size_t)(ic + ir) * (size_t)ldc + (jc + jr);
						if (ib == VSL_DGEMM_MR && jb == VSL_DGEMM_NR) {
							vsl_dgemm_ukernel_6x8_full(kb, alpha, ap_strip, bp_strip, beta_eff,
								c_tile, ldc);
						} else {
							vsl_dgemm_ukernel_6x8_edge(kb, ib, jb, alpha, ap_strip, bp_strip,
								beta_eff, c_tile, ldc);
						}
					}
				}
			}
		}
	}
}

#endif

static void vsl_blas_dgemm_scalar_fallback(int a_trans, int b_trans, int m, int n, int k,
	double alpha, const double *a, int lda, const double *b, int ldb, double beta, double *c,
	int ldc) {
	for (int i = 0; i < m; ++i) {
		for (int j = 0; j < n; ++j) {
			double sum = 0.0;
			for (int p = 0; p < k; ++p) {
				double av = a_trans ? a[(size_t)p * (size_t)lda + i]
									: a[(size_t)i * (size_t)lda + p];
				double bv = b_trans ? b[(size_t)j * (size_t)ldb + p]
									: b[(size_t)p * (size_t)ldb + j];
				sum += av * bv;
			}
			size_t c_idx = (size_t)i * (size_t)ldc + j;
			if (beta == 0.0) {
				c[c_idx] = alpha * sum;
			} else {
				c[c_idx] = alpha * sum + beta * c[c_idx];
			}
		}
	}
}

void vsl_blas_dgemm_avx2(int a_trans, int b_trans, int m, int n, int k, double alpha,
	const double *a, int lda, const double *b, int ldb, double beta, double *c, int ldc) {
	if (m <= 0 || n <= 0 || k <= 0) {
		return;
	}
#if defined(VSL_DGEMM_HAS_AVX2_FMA)
	__builtin_cpu_init();
	if (__builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma")) {
		size_t m_cap = (size_t)(m < VSL_DGEMM_MC ? m : VSL_DGEMM_MC);
		size_t n_cap = (size_t)(n < VSL_DGEMM_NC ? n : VSL_DGEMM_NC);
		size_t k_cap = (size_t)(k < VSL_DGEMM_KC ? k : VSL_DGEMM_KC);
		size_t m_ceil = ((m_cap + VSL_DGEMM_MR - 1u) / VSL_DGEMM_MR) * VSL_DGEMM_MR;
		size_t n_ceil = ((n_cap + VSL_DGEMM_NR - 1u) / VSL_DGEMM_NR) * VSL_DGEMM_NR;
		size_t a_doubles = ((m_ceil * k_cap) + 7u) & ~(size_t)7u;
		size_t b_doubles = n_ceil * k_cap;
		size_t total_doubles = a_doubles + b_doubles;

		if (total_doubles <= VSL_DGEMM_STACK_DOUBLES) {
			__attribute__((aligned(64))) double stack_buf[VSL_DGEMM_STACK_DOUBLES];
			vsl_blas_dgemm_avx2_kernel(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c,
				ldc, stack_buf, stack_buf + a_doubles);
			return;
		}

		int pool_slot = -1;
		void *heap_raw = NULL;
		double *ws = vsl_dgemm_acquire_ws(total_doubles, &pool_slot, &heap_raw);
		if (ws != NULL) {
			vsl_blas_dgemm_avx2_kernel(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c,
				ldc, ws, ws + a_doubles);
			vsl_dgemm_release_ws(pool_slot, heap_raw);
			return;
		}
	}
#endif
	vsl_blas_dgemm_scalar_fallback(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c, ldc);
}
