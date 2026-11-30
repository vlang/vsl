#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

#if (defined(__GNUC__) || defined(__clang__)) && !defined(__TINYC__) \
	&& (defined(__x86_64__) || defined(__i386__))
#include <immintrin.h>
#define VSL_SGEMM_HAS_AVX2_FMA 1
#endif

#define VSL_SGEMM_MR 6
#define VSL_SGEMM_NR 16
#define VSL_SGEMM_KC 256
#define VSL_SGEMM_MC 144
#define VSL_SGEMM_NC 512
#define VSL_SGEMM_STACK_FLOATS 4096
#define VSL_SGEMM_POOL_SLOTS 32

#if defined(VSL_SGEMM_HAS_AVX2_FMA)

typedef struct {
	void *raw_ptr;
	float *aligned_ptr;
	size_t cap_floats;
	int in_use;
} vsl_sgemm_ws_slot;

static vsl_sgemm_ws_slot vsl_sgemm_pool[VSL_SGEMM_POOL_SLOTS];

// Allocates `floats` floats plus 64 bytes of alignment slack. The byte count is
// overflow-checked before it reaches malloc, so a huge request fails cleanly (NULL)
// instead of wrapping around to a small allocation.
static void *vsl_sgemm_alloc_raw(size_t floats) {
	if (floats > (SIZE_MAX - 64u) / sizeof(float)) {
		return NULL;
	}
	return malloc(floats * sizeof(float) + 64u); // DevSkim: ignore DS161085 (size checked above)
}

static float *vsl_sgemm_acquire_ws(size_t needed_floats, int *out_slot, void **out_raw) {
	*out_slot = -1;
	*out_raw = NULL;
	for (int s = 0; s < VSL_SGEMM_POOL_SLOTS; ++s) {
		if (__atomic_exchange_n(&vsl_sgemm_pool[s].in_use, 1, __ATOMIC_ACQUIRE) == 0) {
			if (vsl_sgemm_pool[s].cap_floats < needed_floats) {
				size_t std_cap = (size_t)VSL_SGEMM_MC * (size_t)VSL_SGEMM_KC + 16u
					+ (size_t)VSL_SGEMM_KC * (size_t)VSL_SGEMM_NC;
				size_t alloc_floats = needed_floats > std_cap ? needed_floats : std_cap;
				void *new_raw = vsl_sgemm_alloc_raw(alloc_floats);
				if (!new_raw) {
					__atomic_store_n(&vsl_sgemm_pool[s].in_use, 0, __ATOMIC_RELEASE);
					return NULL;
				}
				free(vsl_sgemm_pool[s].raw_ptr);
				vsl_sgemm_pool[s].raw_ptr = new_raw;
				vsl_sgemm_pool[s].aligned_ptr =
					(float *)(((uintptr_t)new_raw + 63u) & ~(uintptr_t)63u);
				vsl_sgemm_pool[s].cap_floats = alloc_floats;
			}
			*out_slot = s;
			return vsl_sgemm_pool[s].aligned_ptr;
		}
	}
	void *raw = vsl_sgemm_alloc_raw(needed_floats);
	if (!raw) {
		return NULL;
	}
	*out_raw = raw;
	return (float *)(((uintptr_t)raw + 63u) & ~(uintptr_t)63u);
}

static void vsl_sgemm_release_ws(int slot, void *raw) {
	if (slot >= 0) {
		__atomic_store_n(&vsl_sgemm_pool[slot].in_use, 0, __ATOMIC_RELEASE);
	} else if (raw != NULL) {
		free(raw);
	}
}

__attribute__((target("avx2,fma")))
static inline void vsl_transpose_8x8_store(const float *r0, const float *r1, const float *r2,
	const float *r3, const float *r4, const float *r5, const float *r6, const float *r7,
	float *dst, int dst_stride) {
	__m256 row0 = _mm256_loadu_ps(r0);
	__m256 row1 = _mm256_loadu_ps(r1);
	__m256 row2 = _mm256_loadu_ps(r2);
	__m256 row3 = _mm256_loadu_ps(r3);
	__m256 row4 = _mm256_loadu_ps(r4);
	__m256 row5 = _mm256_loadu_ps(r5);
	__m256 row6 = _mm256_loadu_ps(r6);
	__m256 row7 = _mm256_loadu_ps(r7);

	__m256 t0 = _mm256_unpacklo_ps(row0, row1);
	__m256 t1 = _mm256_unpackhi_ps(row0, row1);
	__m256 t2 = _mm256_unpacklo_ps(row2, row3);
	__m256 t3 = _mm256_unpackhi_ps(row2, row3);
	__m256 t4 = _mm256_unpacklo_ps(row4, row5);
	__m256 t5 = _mm256_unpackhi_ps(row4, row5);
	__m256 t6 = _mm256_unpacklo_ps(row6, row7);
	__m256 t7 = _mm256_unpackhi_ps(row6, row7);

	__m256 tt0 = _mm256_shuffle_ps(t0, t2, _MM_SHUFFLE(1, 0, 1, 0));
	__m256 tt1 = _mm256_shuffle_ps(t0, t2, _MM_SHUFFLE(3, 2, 3, 2));
	__m256 tt2 = _mm256_shuffle_ps(t1, t3, _MM_SHUFFLE(1, 0, 1, 0));
	__m256 tt3 = _mm256_shuffle_ps(t1, t3, _MM_SHUFFLE(3, 2, 3, 2));
	__m256 tt4 = _mm256_shuffle_ps(t4, t6, _MM_SHUFFLE(1, 0, 1, 0));
	__m256 tt5 = _mm256_shuffle_ps(t4, t6, _MM_SHUFFLE(3, 2, 3, 2));
	__m256 tt6 = _mm256_shuffle_ps(t5, t7, _MM_SHUFFLE(1, 0, 1, 0));
	__m256 tt7 = _mm256_shuffle_ps(t5, t7, _MM_SHUFFLE(3, 2, 3, 2));

	_mm256_store_ps(dst + 0 * dst_stride, _mm256_permute2f128_ps(tt0, tt4, 0x20));
	_mm256_store_ps(dst + 1 * dst_stride, _mm256_permute2f128_ps(tt1, tt5, 0x20));
	_mm256_store_ps(dst + 2 * dst_stride, _mm256_permute2f128_ps(tt2, tt6, 0x20));
	_mm256_store_ps(dst + 3 * dst_stride, _mm256_permute2f128_ps(tt3, tt7, 0x20));
	_mm256_store_ps(dst + 4 * dst_stride, _mm256_permute2f128_ps(tt0, tt4, 0x31));
	_mm256_store_ps(dst + 5 * dst_stride, _mm256_permute2f128_ps(tt1, tt5, 0x31));
	_mm256_store_ps(dst + 6 * dst_stride, _mm256_permute2f128_ps(tt2, tt6, 0x31));
	_mm256_store_ps(dst + 7 * dst_stride, _mm256_permute2f128_ps(tt3, tt7, 0x31));
}

__attribute__((target("avx2,fma")))
static void vsl_pack_a_panel(int a_trans, int mb, int kb, const float *a, int lda, float *ap) {
	int ir = 0;
	for (; ir + VSL_SGEMM_MR <= mb; ir += VSL_SGEMM_MR) {
		if (a_trans) {
			const float *col = a + ir;
			for (int p = 0; p < kb; ++p) {
				const float *src = col + (size_t)p * (size_t)lda;
				ap[0] = src[0];
				ap[1] = src[1];
				ap[2] = src[2];
				ap[3] = src[3];
				ap[4] = src[4];
				ap[5] = src[5];
				ap += VSL_SGEMM_MR;
			}
		} else {
			const float *r0 = a + (size_t)ir * (size_t)lda;
			const float *r1 = r0 + lda;
			const float *r2 = r1 + lda;
			const float *r3 = r2 + lda;
			const float *r4 = r3 + lda;
			const float *r5 = r4 + lda;
			int p = 0;
			for (; p + 4 <= kb; p += 4) {
				float a00 = r0[p], a10 = r1[p], a20 = r2[p], a30 = r3[p], a40 = r4[p], a50 = r5[p];
				float a01 = r0[p + 1], a11 = r1[p + 1], a21 = r2[p + 1], a31 = r3[p + 1],
					  a41 = r4[p + 1], a51 = r5[p + 1];
				float a02 = r0[p + 2], a12 = r1[p + 2], a22 = r2[p + 2], a32 = r3[p + 2],
					  a42 = r4[p + 2], a52 = r5[p + 2];
				float a03 = r0[p + 3], a13 = r1[p + 3], a23 = r2[p + 3], a33 = r3[p + 3],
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
				ap += VSL_SGEMM_MR;
			}
		}
	}
	if (ir < mb) {
		int ib = mb - ir;
		for (int p = 0; p < kb; ++p) {
			if (a_trans) {
				const float *src = a + (size_t)p * (size_t)lda + ir;
				for (int ii = 0; ii < ib; ++ii) {
					ap[ii] = src[ii];
				}
			} else {
				for (int ii = 0; ii < ib; ++ii) {
					ap[ii] = a[(size_t)(ir + ii) * (size_t)lda + p];
				}
			}
			for (int ii = ib; ii < VSL_SGEMM_MR; ++ii) {
				ap[ii] = 0.0f;
			}
			ap += VSL_SGEMM_MR;
		}
	}
}

__attribute__((target("avx2,fma")))
static void vsl_pack_b_panel(int b_trans, int kb, int nb, const float *b, int ldb, float *bp) {
	int jr = 0;
	for (; jr + VSL_SGEMM_NR <= nb; jr += VSL_SGEMM_NR) {
		if (!b_trans) {
			for (int p = 0; p < kb; ++p) {
				const float *src = b + (size_t)p * (size_t)ldb + jr;
				__m256 v0 = _mm256_loadu_ps(src);
				__m256 v1 = _mm256_loadu_ps(src + 8);
				_mm256_store_ps(bp, v0);
				_mm256_store_ps(bp + 8, v1);
				bp += VSL_SGEMM_NR;
			}
		} else {
			const float *r0 = b + (size_t)(jr + 0) * (size_t)ldb;
			const float *r1 = r0 + ldb;
			const float *r2 = r1 + ldb;
			const float *r3 = r2 + ldb;
			const float *r4 = r3 + ldb;
			const float *r5 = r4 + ldb;
			const float *r6 = r5 + ldb;
			const float *r7 = r6 + ldb;
			const float *r8 = r7 + ldb;
			const float *r9 = r8 + ldb;
			const float *r10 = r9 + ldb;
			const float *r11 = r10 + ldb;
			const float *r12 = r11 + ldb;
			const float *r13 = r12 + ldb;
			const float *r14 = r13 + ldb;
			const float *r15 = r14 + ldb;
			int p = 0;
			for (; p + 8 <= kb; p += 8) {
				vsl_transpose_8x8_store(r0 + p, r1 + p, r2 + p, r3 + p, r4 + p, r5 + p, r6 + p,
					r7 + p, bp, VSL_SGEMM_NR);
				vsl_transpose_8x8_store(r8 + p, r9 + p, r10 + p, r11 + p, r12 + p, r13 + p,
					r14 + p, r15 + p, bp + 8, VSL_SGEMM_NR);
				bp += 8 * VSL_SGEMM_NR;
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
				bp[8] = r8[p];
				bp[9] = r9[p];
				bp[10] = r10[p];
				bp[11] = r11[p];
				bp[12] = r12[p];
				bp[13] = r13[p];
				bp[14] = r14[p];
				bp[15] = r15[p];
				bp += VSL_SGEMM_NR;
			}
		}
	}
	if (jr < nb) {
		int jb = nb - jr;
		for (int p = 0; p < kb; ++p) {
			if (!b_trans) {
				const float *src = b + (size_t)p * (size_t)ldb + jr;
				for (int jj = 0; jj < jb; ++jj) {
					bp[jj] = src[jj];
				}
			} else {
				for (int jj = 0; jj < jb; ++jj) {
					bp[jj] = b[(size_t)(jr + jj) * (size_t)ldb + p];
				}
			}
			for (int jj = jb; jj < VSL_SGEMM_NR; ++jj) {
				bp[jj] = 0.0f;
			}
			bp += VSL_SGEMM_NR;
		}
	}
}

#define VSL_SGEMM_FMA_STEP(ap_off, bp_off)               \
	do {                                                 \
		b0 = _mm256_load_ps(bp + (bp_off));              \
		b1 = _mm256_load_ps(bp + (bp_off) + 8);          \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 0);     \
		c00 = _mm256_fmadd_ps(a0, b0, c00);              \
		c01 = _mm256_fmadd_ps(a0, b1, c01);              \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 1);     \
		c10 = _mm256_fmadd_ps(a0, b0, c10);              \
		c11 = _mm256_fmadd_ps(a0, b1, c11);              \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 2);     \
		c20 = _mm256_fmadd_ps(a0, b0, c20);              \
		c21 = _mm256_fmadd_ps(a0, b1, c21);              \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 3);     \
		c30 = _mm256_fmadd_ps(a0, b0, c30);              \
		c31 = _mm256_fmadd_ps(a0, b1, c31);              \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 4);     \
		c40 = _mm256_fmadd_ps(a0, b0, c40);              \
		c41 = _mm256_fmadd_ps(a0, b1, c41);              \
		a0 = _mm256_broadcast_ss(ap + (ap_off) + 5);     \
		c50 = _mm256_fmadd_ps(a0, b0, c50);              \
		c51 = _mm256_fmadd_ps(a0, b1, c51);              \
	} while (0)

__attribute__((noinline, target("avx2,fma")))
static void vsl_sgemm_ukernel_6x16_full(int kb, float alpha, const float * restrict ap,
	const float * restrict bp, float beta_eff, float * restrict c, int ldc) {
	__m256 c00 = _mm256_setzero_ps();
	__m256 c01 = _mm256_setzero_ps();
	__m256 c10 = _mm256_setzero_ps();
	__m256 c11 = _mm256_setzero_ps();
	__m256 c20 = _mm256_setzero_ps();
	__m256 c21 = _mm256_setzero_ps();
	__m256 c30 = _mm256_setzero_ps();
	__m256 c31 = _mm256_setzero_ps();
	__m256 c40 = _mm256_setzero_ps();
	__m256 c41 = _mm256_setzero_ps();
	__m256 c50 = _mm256_setzero_ps();
	__m256 c51 = _mm256_setzero_ps();

	__m256 b0, b1, a0;
	int p = 0;
	for (; p + 4 <= kb; p += 4) {
		_mm_prefetch((const char *)(ap + 96), _MM_HINT_T0);
		_mm_prefetch((const char *)(bp + 256), _MM_HINT_T0);
		VSL_SGEMM_FMA_STEP(0, 0);
		VSL_SGEMM_FMA_STEP(6, 16);
		VSL_SGEMM_FMA_STEP(12, 32);
		VSL_SGEMM_FMA_STEP(18, 48);
		ap += 24;
		bp += 64;
	}
	for (; p < kb; ++p) {
		VSL_SGEMM_FMA_STEP(0, 0);
		ap += 6;
		bp += 16;
	}

	if (alpha != 1.0f) {
		__m256 valpha = _mm256_set1_ps(alpha);
		c00 = _mm256_mul_ps(c00, valpha);
		c01 = _mm256_mul_ps(c01, valpha);
		c10 = _mm256_mul_ps(c10, valpha);
		c11 = _mm256_mul_ps(c11, valpha);
		c20 = _mm256_mul_ps(c20, valpha);
		c21 = _mm256_mul_ps(c21, valpha);
		c30 = _mm256_mul_ps(c30, valpha);
		c31 = _mm256_mul_ps(c31, valpha);
		c40 = _mm256_mul_ps(c40, valpha);
		c41 = _mm256_mul_ps(c41, valpha);
		c50 = _mm256_mul_ps(c50, valpha);
		c51 = _mm256_mul_ps(c51, valpha);
	}

	float *cr0 = c;
	float *cr1 = cr0 + ldc;
	float *cr2 = cr1 + ldc;
	float *cr3 = cr2 + ldc;
	float *cr4 = cr3 + ldc;
	float *cr5 = cr4 + ldc;
	if (beta_eff == 0.0f) {
		_mm256_storeu_ps(cr0, c00);
		_mm256_storeu_ps(cr0 + 8, c01);
		_mm256_storeu_ps(cr1, c10);
		_mm256_storeu_ps(cr1 + 8, c11);
		_mm256_storeu_ps(cr2, c20);
		_mm256_storeu_ps(cr2 + 8, c21);
		_mm256_storeu_ps(cr3, c30);
		_mm256_storeu_ps(cr3 + 8, c31);
		_mm256_storeu_ps(cr4, c40);
		_mm256_storeu_ps(cr4 + 8, c41);
		_mm256_storeu_ps(cr5, c50);
		_mm256_storeu_ps(cr5 + 8, c51);
	} else if (beta_eff == 1.0f) {
		_mm256_storeu_ps(cr0, _mm256_add_ps(c00, _mm256_loadu_ps(cr0)));
		_mm256_storeu_ps(cr0 + 8, _mm256_add_ps(c01, _mm256_loadu_ps(cr0 + 8)));
		_mm256_storeu_ps(cr1, _mm256_add_ps(c10, _mm256_loadu_ps(cr1)));
		_mm256_storeu_ps(cr1 + 8, _mm256_add_ps(c11, _mm256_loadu_ps(cr1 + 8)));
		_mm256_storeu_ps(cr2, _mm256_add_ps(c20, _mm256_loadu_ps(cr2)));
		_mm256_storeu_ps(cr2 + 8, _mm256_add_ps(c21, _mm256_loadu_ps(cr2 + 8)));
		_mm256_storeu_ps(cr3, _mm256_add_ps(c30, _mm256_loadu_ps(cr3)));
		_mm256_storeu_ps(cr3 + 8, _mm256_add_ps(c31, _mm256_loadu_ps(cr3 + 8)));
		_mm256_storeu_ps(cr4, _mm256_add_ps(c40, _mm256_loadu_ps(cr4)));
		_mm256_storeu_ps(cr4 + 8, _mm256_add_ps(c41, _mm256_loadu_ps(cr4 + 8)));
		_mm256_storeu_ps(cr5, _mm256_add_ps(c50, _mm256_loadu_ps(cr5)));
		_mm256_storeu_ps(cr5 + 8, _mm256_add_ps(c51, _mm256_loadu_ps(cr5 + 8)));
	} else {
		__m256 vbeta = _mm256_set1_ps(beta_eff);
		_mm256_storeu_ps(cr0, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr0), c00));
		_mm256_storeu_ps(cr0 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr0 + 8), c01));
		_mm256_storeu_ps(cr1, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr1), c10));
		_mm256_storeu_ps(cr1 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr1 + 8), c11));
		_mm256_storeu_ps(cr2, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr2), c20));
		_mm256_storeu_ps(cr2 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr2 + 8), c21));
		_mm256_storeu_ps(cr3, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr3), c30));
		_mm256_storeu_ps(cr3 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr3 + 8), c31));
		_mm256_storeu_ps(cr4, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr4), c40));
		_mm256_storeu_ps(cr4 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr4 + 8), c41));
		_mm256_storeu_ps(cr5, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr5), c50));
		_mm256_storeu_ps(cr5 + 8, _mm256_fmadd_ps(vbeta, _mm256_loadu_ps(cr5 + 8), c51));
	}
}

__attribute__((noinline, target("avx2,fma")))
static void vsl_sgemm_ukernel_6x16_edge(int kb, int ib, int jb, float alpha,
	const float * restrict ap, const float * restrict bp, float beta_eff, float * restrict c,
	int ldc) {
	__m256 c00 = _mm256_setzero_ps();
	__m256 c01 = _mm256_setzero_ps();
	__m256 c10 = _mm256_setzero_ps();
	__m256 c11 = _mm256_setzero_ps();
	__m256 c20 = _mm256_setzero_ps();
	__m256 c21 = _mm256_setzero_ps();
	__m256 c30 = _mm256_setzero_ps();
	__m256 c31 = _mm256_setzero_ps();
	__m256 c40 = _mm256_setzero_ps();
	__m256 c41 = _mm256_setzero_ps();
	__m256 c50 = _mm256_setzero_ps();
	__m256 c51 = _mm256_setzero_ps();

	__m256 b0, b1, a0;
	int p = 0;
	for (; p + 4 <= kb; p += 4) {
		VSL_SGEMM_FMA_STEP(0, 0);
		VSL_SGEMM_FMA_STEP(6, 16);
		VSL_SGEMM_FMA_STEP(12, 32);
		VSL_SGEMM_FMA_STEP(18, 48);
		ap += 24;
		bp += 64;
	}
	for (; p < kb; ++p) {
		VSL_SGEMM_FMA_STEP(0, 0);
		ap += 6;
		bp += 16;
	}

	if (alpha != 1.0f) {
		__m256 valpha = _mm256_set1_ps(alpha);
		c00 = _mm256_mul_ps(c00, valpha);
		c01 = _mm256_mul_ps(c01, valpha);
		c10 = _mm256_mul_ps(c10, valpha);
		c11 = _mm256_mul_ps(c11, valpha);
		c20 = _mm256_mul_ps(c20, valpha);
		c21 = _mm256_mul_ps(c21, valpha);
		c30 = _mm256_mul_ps(c30, valpha);
		c31 = _mm256_mul_ps(c31, valpha);
		c40 = _mm256_mul_ps(c40, valpha);
		c41 = _mm256_mul_ps(c41, valpha);
		c50 = _mm256_mul_ps(c50, valpha);
		c51 = _mm256_mul_ps(c51, valpha);
	}

	__attribute__((aligned(32))) float tmp[VSL_SGEMM_MR][VSL_SGEMM_NR];
	_mm256_store_ps(&tmp[0][0], c00);
	_mm256_store_ps(&tmp[0][8], c01);
	_mm256_store_ps(&tmp[1][0], c10);
	_mm256_store_ps(&tmp[1][8], c11);
	_mm256_store_ps(&tmp[2][0], c20);
	_mm256_store_ps(&tmp[2][8], c21);
	_mm256_store_ps(&tmp[3][0], c30);
	_mm256_store_ps(&tmp[3][8], c31);
	_mm256_store_ps(&tmp[4][0], c40);
	_mm256_store_ps(&tmp[4][8], c41);
	_mm256_store_ps(&tmp[5][0], c50);
	_mm256_store_ps(&tmp[5][8], c51);
	if (beta_eff == 0.0f) {
		for (int ii = 0; ii < ib; ++ii) {
			float *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] = tmp[ii][jj];
			}
		}
	} else if (beta_eff == 1.0f) {
		for (int ii = 0; ii < ib; ++ii) {
			float *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] += tmp[ii][jj];
			}
		}
	} else {
		for (int ii = 0; ii < ib; ++ii) {
			float *crow = c + (size_t)ii * (size_t)ldc;
			for (int jj = 0; jj < jb; ++jj) {
				crow[jj] = beta_eff * crow[jj] + tmp[ii][jj];
			}
		}
	}
}

#undef VSL_SGEMM_FMA_STEP

__attribute__((target("avx2,fma")))
static void vsl_blas_sgemm_avx2_kernel(int a_trans, int b_trans, int m, int n, int k, float alpha,
	const float *a, int lda, const float *b, int ldb, float beta, float *c, int ldc,
	float *a_packed, float *b_packed) {
	for (int jc = 0; jc < n; jc += VSL_SGEMM_NC) {
		int nb = (n - jc < VSL_SGEMM_NC) ? (n - jc) : VSL_SGEMM_NC;
		for (int pc = 0; pc < k; pc += VSL_SGEMM_KC) {
			int kb = (k - pc < VSL_SGEMM_KC) ? (k - pc) : VSL_SGEMM_KC;
			float beta_eff = (pc == 0) ? beta : 1.0f;
			const float *b_src = b_trans ? (b + (size_t)jc * (size_t)ldb + pc)
										 : (b + (size_t)pc * (size_t)ldb + jc);
			vsl_pack_b_panel(b_trans, kb, nb, b_src, ldb, b_packed);
			for (int ic = 0; ic < m; ic += VSL_SGEMM_MC) {
				int mb = (m - ic < VSL_SGEMM_MC) ? (m - ic) : VSL_SGEMM_MC;
				const float *a_src = a_trans ? (a + (size_t)pc * (size_t)lda + ic)
											 : (a + (size_t)ic * (size_t)lda + pc);
				vsl_pack_a_panel(a_trans, mb, kb, a_src, lda, a_packed);
				for (int jr = 0; jr < nb; jr += VSL_SGEMM_NR) {
					int jb = (nb - jr < VSL_SGEMM_NR) ? (nb - jr) : VSL_SGEMM_NR;
					const float *bp_strip =
						b_packed + (size_t)(jr / VSL_SGEMM_NR) * (size_t)kb * VSL_SGEMM_NR;
					for (int ir = 0; ir < mb; ir += VSL_SGEMM_MR) {
						int ib = (mb - ir < VSL_SGEMM_MR) ? (mb - ir) : VSL_SGEMM_MR;
						const float *ap_strip =
							a_packed + (size_t)(ir / VSL_SGEMM_MR) * (size_t)kb * VSL_SGEMM_MR;
						float *c_tile = c + (size_t)(ic + ir) * (size_t)ldc + (jc + jr);
						if (ib == VSL_SGEMM_MR && jb == VSL_SGEMM_NR) {
							vsl_sgemm_ukernel_6x16_full(kb, alpha, ap_strip, bp_strip, beta_eff,
								c_tile, ldc);
						} else {
							vsl_sgemm_ukernel_6x16_edge(kb, ib, jb, alpha, ap_strip, bp_strip,
								beta_eff, c_tile, ldc);
						}
					}
				}
			}
		}
	}
}

#endif

static void vsl_blas_sgemm_scalar_fallback(int a_trans, int b_trans, int m, int n, int k,
	float alpha, const float *a, int lda, const float *b, int ldb, float beta, float *c,
	int ldc) {
	for (int i = 0; i < m; ++i) {
		for (int j = 0; j < n; ++j) {
			float sum = 0.0f;
			for (int p = 0; p < k; ++p) {
				float av = a_trans ? a[(size_t)p * (size_t)lda + i]
								   : a[(size_t)i * (size_t)lda + p];
				float bv = b_trans ? b[(size_t)j * (size_t)ldb + p]
								   : b[(size_t)p * (size_t)ldb + j];
				sum += av * bv;
			}
			size_t c_idx = (size_t)i * (size_t)ldc + j;
			if (beta == 0.0f) {
				c[c_idx] = alpha * sum;
			} else {
				c[c_idx] = alpha * sum + beta * c[c_idx];
			}
		}
	}
}

void vsl_blas_sgemm_avx2(int a_trans, int b_trans, int m, int n, int k, float alpha,
	const float *a, int lda, const float *b, int ldb, float beta, float *c, int ldc) {
	if (m <= 0 || n <= 0 || k <= 0) {
		return;
	}
#if defined(VSL_SGEMM_HAS_AVX2_FMA)
	__builtin_cpu_init();
	if (__builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma")) {
		size_t m_cap = (size_t)(m < VSL_SGEMM_MC ? m : VSL_SGEMM_MC);
		size_t n_cap = (size_t)(n < VSL_SGEMM_NC ? n : VSL_SGEMM_NC);
		size_t k_cap = (size_t)(k < VSL_SGEMM_KC ? k : VSL_SGEMM_KC);
		size_t m_ceil = ((m_cap + VSL_SGEMM_MR - 1u) / VSL_SGEMM_MR) * VSL_SGEMM_MR;
		size_t n_ceil = ((n_cap + VSL_SGEMM_NR - 1u) / VSL_SGEMM_NR) * VSL_SGEMM_NR;
		size_t a_floats = ((m_ceil * k_cap) + 15u) & ~(size_t)15u;
		size_t b_floats = n_ceil * k_cap;
		size_t total_floats = a_floats + b_floats;

		if (total_floats <= VSL_SGEMM_STACK_FLOATS) {
			__attribute__((aligned(64))) float stack_buf[VSL_SGEMM_STACK_FLOATS];
			vsl_blas_sgemm_avx2_kernel(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c,
				ldc, stack_buf, stack_buf + a_floats);
			return;
		}

		int pool_slot = -1;
		void *heap_raw = NULL;
		float *ws = vsl_sgemm_acquire_ws(total_floats, &pool_slot, &heap_raw);
		if (ws != NULL) {
			vsl_blas_sgemm_avx2_kernel(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c,
				ldc, ws, ws + a_floats);
			vsl_sgemm_release_ws(pool_slot, heap_raw);
			return;
		}
	}
#endif
	vsl_blas_sgemm_scalar_fallback(a_trans, b_trans, m, n, k, alpha, a, lda, b, ldb, beta, c, ldc);
}
