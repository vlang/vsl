// Vectorized contiguous reductions for float64 slices: min/max (NumPy NaN
// semantics), first-occurrence argmin/argmax and pairwise sum, with runtime
// CPUID dispatch (AVX2). 4 lanes per vector, 4 independent vectors per
// iteration to hide the latency of the min/max/add instructions.
//
// The dispatch functions return 0 when the AVX2 kernels are unavailable (other
// targets, TCC, CPUs without AVX2); the V wrapper then runs its pure-V loop.
//
// Same file layout as vmath_avx2.c: the C code is guarded by __GNUC__ /
// __x86_64__ / !__TINYC__ and the f32 sibling is generated from this file by
// swapping the macro block below.

#include <stddef.h>
#include <stdint.h>

#if (defined(__GNUC__) || defined(__clang__)) && !defined(__TINYC__) \
	&& (defined(__x86_64__) || defined(__i386__))
#include <immintrin.h>
#define VSL_F64R_AVX2 1
#define VSL_F64R_TGT __attribute__((target("avx2")))
#define VSL_F64R_INL VSL_F64R_TGT static inline __attribute__((always_inline))

static int vsl_f64r_supported(void) {
	__builtin_cpu_init();
	return __builtin_cpu_supports("avx2");
}

// ---- type macro block (replaced for float32) ----
#define RT double
#define RV __m256d
#define RLANES 4
#define RNAN __builtin_nan("")
#define RSET1(a) _mm256_set1_pd(a)
#define RLOAD(p) _mm256_loadu_pd(p)
#define RMIN(a, b) _mm256_min_pd(a, b)
#define RMAX(a, b) _mm256_max_pd(a, b)
#define RADD(a, b) _mm256_add_pd(a, b)
#define RZERO() _mm256_setzero_pd()
#define ROR(a, b) _mm256_or_pd(a, b)
#define RUNORD(a) _mm256_cmp_pd(a, a, _CMP_UNORD_Q)
#define REQ(a, b) _mm256_cmp_pd(a, b, _CMP_EQ_OQ)
#define RMASK(a) _mm256_movemask_pd(a)
#define RSTORE(p, a) _mm256_storeu_pd(p, a)
#define RISIGN() _mm256_set1_epi64x((long long)0x8000000000000000ULL)
#define RIEQ(a, b) _mm256_cmpeq_epi64(a, b)
#define RILOAD(p) _mm256_loadu_si256((const __m256i *)(p))
#define RIMASK(a) _mm256_movemask_pd(_mm256_castsi256_pd(a))
// ---- end type macro block ----

#define RFULL ((1 << RLANES) - 1)
#define RBLK 1024

// Core min/max scan. Returns 1 when a NaN is present (the extrema are then
// meaningless). Signed zeros are unordered here: when the result is +-0 it
// may be either; callers normalize it (see fix_zero_*).
VSL_F64R_INL int vsl_f64r_core(int64_t n, const RT *x, RT *pmn, RT *pmx, int wmin, int wmax) {
	int64_t i = 0;
	RT smn, smx;
	int nan = 0;
	if (n >= RLANES) {
		RV v = RLOAD(x);
		RV mn0 = v, mn1 = v, mn2 = v, mn3 = v;
		RV mx0 = v, mx1 = v, mx2 = v, mx3 = v;
		RV nv = RUNORD(v);
		for (i = RLANES; i + 4 * RLANES <= n; i += 4 * RLANES) {
			RV a = RLOAD(x + i);
			RV b = RLOAD(x + i + RLANES);
			RV c = RLOAD(x + i + 2 * RLANES);
			RV d = RLOAD(x + i + 3 * RLANES);
			if (wmin) {
				mn0 = RMIN(a, mn0);
				mn1 = RMIN(b, mn1);
				mn2 = RMIN(c, mn2);
				mn3 = RMIN(d, mn3);
			}
			if (wmax) {
				mx0 = RMAX(a, mx0);
				mx1 = RMAX(b, mx1);
				mx2 = RMAX(c, mx2);
				mx3 = RMAX(d, mx3);
			}
			nv = ROR(nv, ROR(ROR(RUNORD(a), RUNORD(b)), ROR(RUNORD(c), RUNORD(d))));
		}
		for (; i + RLANES <= n; i += RLANES) {
			RV a = RLOAD(x + i);
			if (wmin) {
				mn0 = RMIN(a, mn0);
			}
			if (wmax) {
				mx0 = RMAX(a, mx0);
			}
			nv = ROR(nv, RUNORD(a));
		}
		if (RMASK(nv) != 0) {
			return 1;
		}
		RT t[RLANES];
		mn0 = RMIN(RMIN(mn0, mn1), RMIN(mn2, mn3));
		mx0 = RMAX(RMAX(mx0, mx1), RMAX(mx2, mx3));
		RSTORE(t, mn0);
		smn = t[0];
		for (int k = 1; k < RLANES; k++) {
			if (t[k] < smn) {
				smn = t[k];
			}
		}
		RSTORE(t, mx0);
		smx = t[0];
		for (int k = 1; k < RLANES; k++) {
			if (t[k] > smx) {
				smx = t[k];
			}
		}
	} else {
		smn = x[0];
		smx = x[0];
		nan = x[0] != x[0];
		i = 1;
	}
	for (; i < n; i++) {
		RT v = x[i];
		nan |= v != v;
		if (v < smn) {
			smn = v;
		}
		if (v > smx) {
			smx = v;
		}
	}
	*pmn = smn;
	*pmx = smx;
	return nan;
}

// Reports whether any element is a zero whose sign bit equals `neg`.
VSL_F64R_TGT static int vsl_f64r_has_zero(int64_t n, const RT *x, int neg) {
	int64_t i = 0;
	__m256i target = neg ? RISIGN() : _mm256_setzero_si256();
	for (; i + RLANES <= n; i += RLANES) {
		if (RIMASK(RIEQ(RILOAD(x + i), target)) != 0) {
			return 1;
		}
	}
	for (; i < n; i++) {
		if (x[i] == 0 && (__builtin_signbit(x[i]) != 0) == (neg != 0)) {
			return 1;
		}
	}
	return 0;
}

// minmax: out[0] = min, out[1] = max with NaN propagation; -0 < +0 for min
// and max (IEEE 754-2019 minimum/maximum).
VSL_F64R_TGT static void vsl_f64r_minmax_avx2(int64_t n, const RT *x, RT *out) {
	RT mn, mx;
	if (vsl_f64r_core(n, x, &mn, &mx, 1, 1)) {
		out[0] = out[1] = RNAN;
		return;
	}
	if (mn == 0 && !__builtin_signbit(mn) && vsl_f64r_has_zero(n, x, 1)) {
		mn = -0.0;
	}
	if (mx == 0 && __builtin_signbit(mx) && vsl_f64r_has_zero(n, x, 0)) {
		mx = 0.0;
	}
	out[0] = mn;
	out[1] = mx;
}

VSL_F64R_TGT static void vsl_f64r_min_avx2(int64_t n, const RT *x, RT *out) {
	RT mn, mx;
	if (vsl_f64r_core(n, x, &mn, &mx, 1, 0)) {
		*out = RNAN;
		return;
	}
	if (mn == 0 && !__builtin_signbit(mn) && vsl_f64r_has_zero(n, x, 1)) {
		mn = -0.0;
	}
	*out = mn;
}

VSL_F64R_TGT static void vsl_f64r_max_avx2(int64_t n, const RT *x, RT *out) {
	RT mn, mx;
	if (vsl_f64r_core(n, x, &mn, &mx, 0, 1)) {
		*out = RNAN;
		return;
	}
	if (mx == 0 && __builtin_signbit(mx) && vsl_f64r_has_zero(n, x, 0)) {
		mx = 0.0;
	}
	*out = mx;
}

// First index i with x[i] != x[i], or n when there is none.
VSL_F64R_TGT static int64_t vsl_f64r_first_nan(int64_t n, const RT *x) {
	int64_t i = 0;
	for (; i + RLANES <= n; i += RLANES) {
		int m = RMASK(RUNORD(RLOAD(x + i)));
		if (m != 0) {
			return i + __builtin_ctz(m);
		}
	}
	for (; i < n; i++) {
		if (x[i] != x[i]) {
			return i;
		}
	}
	return n;
}

// First index i with x[i] == m (signed zeros compare equal), or n.
VSL_F64R_TGT static int64_t vsl_f64r_first_eq(int64_t n, const RT *x, RT m) {
	int64_t i = 0;
	RV mv = RSET1(m);
	for (; i + RLANES <= n; i += RLANES) {
		int k = RMASK(REQ(RLOAD(x + i), mv));
		if (k != 0) {
			return i + __builtin_ctz(k);
		}
	}
	for (; i < n; i++) {
		if (x[i] == m) {
			return i;
		}
	}
	return n;
}

// Blocked single-pass arg search: each block of RARGBLK elements (L1
// resident) is reduced with the fast min/max core; only when a block improves
// on the running best (strictly, so the first occurrence wins) is it scanned
// for the position. That happens O(log n) times on random data.
#define RARGBLK 2048

VSL_F64R_TGT static int64_t vsl_f64r_arg_avx2(int64_t n, const RT *x, int is_max) {
	RT best = 0;
	int64_t best_idx = -1;
	for (int64_t b = 0; b < n; b += RARGBLK) {
		int64_t len = n - b < RARGBLK ? n - b : RARGBLK;
		RT mn, mx;
		if (vsl_f64r_core(len, x + b, &mn, &mx, !is_max, is_max)) {
			return b + vsl_f64r_first_nan(len, x + b);
		}
		RT v = is_max ? mx : mn;
		if (best_idx < 0 || (is_max ? v > best : v < best)) {
			best = v;
			best_idx = b + vsl_f64r_first_eq(len, x + b, v);
		}
	}
	return best_idx;
}

// Pairwise sum: blocks of up to RBLK elements are summed with 4 vectors of
// independent lanes; larger inputs are split in half (the split point is a
// multiple of 4*RLANES) and the halves added.
VSL_F64R_TGT static RT vsl_f64r_sum_block(int64_t n, const RT *x) {
	int64_t i = 0;
	RV a0 = RZERO(), a1 = RZERO(), a2 = RZERO(), a3 = RZERO();
	for (; i + 4 * RLANES <= n; i += 4 * RLANES) {
		a0 = RADD(a0, RLOAD(x + i));
		a1 = RADD(a1, RLOAD(x + i + RLANES));
		a2 = RADD(a2, RLOAD(x + i + 2 * RLANES));
		a3 = RADD(a3, RLOAD(x + i + 3 * RLANES));
	}
	for (; i + RLANES <= n; i += RLANES) {
		a0 = RADD(a0, RLOAD(x + i));
	}
	a0 = RADD(RADD(a0, a1), RADD(a2, a3));
	RT t[RLANES];
	RSTORE(t, a0);
	RT s = 0;
	// Pairwise horizontal reduction of the lanes.
	for (int w = RLANES / 2; w >= 1; w /= 2) {
		for (int k = 0; k < w; k++) {
			t[k] = t[k] + t[k + w];
		}
	}
	s = t[0];
	for (; i < n; i++) {
		s += x[i];
	}
	return s;
}

VSL_F64R_TGT static RT vsl_f64r_sum_rec(int64_t n, const RT *x) {
	if (n <= RBLK) {
		return vsl_f64r_sum_block(n, x);
	}
	int64_t n2 = n / 2;
	n2 -= n2 % (4 * RLANES);
	return vsl_f64r_sum_rec(n2, x) + vsl_f64r_sum_rec(n - n2, x + n2);
}
#endif

#if defined(VSL_F64R_AVX2)
int vsl_f64r_available(void) {
	return vsl_f64r_supported();
}

int vsl_f64r_minmax_dispatch(int64_t n, const double *x, double *out) {
	if (!vsl_f64r_supported()) {
		return 0;
	}
	vsl_f64r_minmax_avx2(n, x, out);
	return 1;
}

int vsl_f64r_min_dispatch(int64_t n, const double *x, double *out) {
	if (!vsl_f64r_supported()) {
		return 0;
	}
	vsl_f64r_min_avx2(n, x, out);
	return 1;
}

int vsl_f64r_max_dispatch(int64_t n, const double *x, double *out) {
	if (!vsl_f64r_supported()) {
		return 0;
	}
	vsl_f64r_max_avx2(n, x, out);
	return 1;
}

int vsl_f64r_arg_dispatch(int64_t n, const double *x, int is_max, int64_t *out) {
	if (!vsl_f64r_supported()) {
		return 0;
	}
	*out = vsl_f64r_arg_avx2(n, x, is_max);
	return 1;
}

int vsl_f64r_sum_dispatch(int64_t n, const double *x, double *out) {
	if (!vsl_f64r_supported()) {
		return 0;
	}
	*out = vsl_f64r_sum_rec(n, x);
	return 1;
}
#else
int vsl_f64r_available(void) {
	return 0;
}

int vsl_f64r_minmax_dispatch(int64_t n, const double *x, double *out) {
	(void)n;
	(void)x;
	(void)out;
	return 0;
}

int vsl_f64r_min_dispatch(int64_t n, const double *x, double *out) {
	(void)n;
	(void)x;
	(void)out;
	return 0;
}

int vsl_f64r_max_dispatch(int64_t n, const double *x, double *out) {
	(void)n;
	(void)x;
	(void)out;
	return 0;
}

int vsl_f64r_arg_dispatch(int64_t n, const double *x, int is_max, int64_t *out) {
	(void)n;
	(void)x;
	(void)is_max;
	(void)out;
	return 0;
}

int vsl_f64r_sum_dispatch(int64_t n, const double *x, double *out) {
	(void)n;
	(void)x;
	(void)out;
	return 0;
}
#endif
