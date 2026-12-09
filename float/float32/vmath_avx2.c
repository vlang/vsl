// Vectorized exp, expm1, log, log1p, tanh and sigmoid for contiguous float32
// slices, with runtime CPUID dispatch (AVX2 + FMA). 8 lanes per iteration.
//
// Same design as ../float64/vmath_avx2.c: Cody-Waite range reduction plus a
// Taylor polynomial for expm1(r), a two-step power-of-two scaling so
// subnormal results round once, and, for log, the FreeBSD msun e_log.c /
// e_logf.c reduction and s = f/(2+f) rational form (Copyright (C) 1993 by
// Sun Microsystems, Inc.; permission to use, copy, modify, and distribute
// this software is freely granted, provided that this notice is preserved).
// Targets <= 2 ulp; the accuracy sweep in vmath_test.v measures it.

#include <stddef.h>
#include <stdint.h>
#include <string.h>

#if (defined(__GNUC__) || defined(__clang__)) && !defined(__TINYC__) \
	&& (defined(__x86_64__) || defined(__i386__))
#include <immintrin.h>
#define VSL_F32V_AVX2 1
#define VSL_F32V_TGT __attribute__((target("avx2,fma")))

static int vsl_f32v_supported(void) {
	__builtin_cpu_init();
	return __builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma");
}

#define K(x) _mm256_set1_ps(x)
#define KI(x) _mm256_set1_epi32(x)

// r^2 * q(r), q = sum r^j/(j+2)! (Taylor through r^9, |r| <= 0.5), evaluated
// with Estrin's scheme to shorten the dependency chain.
VSL_F32V_TGT static inline __m256 f32v_expm1_w(__m256 r) {
	__m256 r2 = _mm256_mul_ps(r, r);
	__m256 e0_0 = _mm256_fmadd_ps(K((1.0f / 6.0f)), r, K(0.5f));
	__m256 e0_1 = _mm256_fmadd_ps(K((1.0f / 120.0f)), r, K((1.0f / 24.0f)));
	__m256 e0_2 = _mm256_fmadd_ps(K((1.0f / 5040.0f)), r, K((1.0f / 720.0f)));
	__m256 e0_3 = _mm256_fmadd_ps(K((1.0f / 362880.0f)), r, K((1.0f / 40320.0f)));
	__m256 e1_0 = _mm256_fmadd_ps(e0_1, r2, e0_0);
	__m256 e1_1 = _mm256_fmadd_ps(e0_3, r2, e0_2);
	__m256 r4 = _mm256_mul_ps(r2, r2);
	__m256 e2_0 = _mm256_fmadd_ps(e1_1, r4, e1_0);
	return _mm256_mul_ps(r2, e2_0);
}

// x = k*ln2 + r + rlo. k = 0 is forced for |x| < no_reduce_below.
VSL_F32V_TGT static inline __m256 f32v_reduce(__m256 x, __m256i *k, __m256 *rlo,
	float no_reduce_below) {
	__m256 kf = _mm256_round_ps(_mm256_mul_ps(x, K(1.44269504088896341f)),
		_MM_FROUND_TO_NEAREST_INT | _MM_FROUND_NO_EXC);
	__m256 small = _mm256_cmp_ps(_mm256_andnot_ps(K(-0.0f), x), K(no_reduce_below),
		_CMP_LT_OQ);
	kf = _mm256_andnot_ps(small, kf);
	__m256 rh = _mm256_fnmadd_ps(kf, K(6.9313812256e-01f), x);
	__m256 r = _mm256_fnmadd_ps(kf, K(9.0580006145e-06f), rh);
	*rlo = _mm256_fnmadd_ps(kf, K(9.0580006145e-06f), _mm256_sub_ps(rh, r));
	*k = _mm256_cvtps_epi32(kf);
	return r;
}

VSL_F32V_TGT static inline __m256 f32v_expm1_red(__m256 r, __m256 rlo, __m256 *perr) {
	__m256 w = f32v_expm1_w(r);
	__m256 p = _mm256_add_ps(r, w);
	*perr = _mm256_add_ps(_mm256_add_ps(_mm256_sub_ps(r, p), w), _mm256_fmadd_ps(p, rlo, rlo));
	return p;
}

VSL_F32V_TGT static inline __m256 f32v_pow2_i32(__m256i e) {
	return _mm256_castsi256_ps(_mm256_slli_epi32(_mm256_add_epi32(e, KI(127)), 23));
}

VSL_F32V_TGT static inline __m256 f32v_scale(__m256 t, __m256i k) {
	__m256i big = _mm256_cmpgt_epi32(_mm256_abs_epi32(k), KI(120));
	if (_mm256_testz_si256(big, big)) {
		return _mm256_mul_ps(t, f32v_pow2_i32(k));
	}
	__m256i e1 = _mm256_srai_epi32(k, 1);
	__m256i e2 = _mm256_sub_epi32(k, e1);
	return _mm256_mul_ps(_mm256_mul_ps(t, f32v_pow2_i32(e1)), f32v_pow2_i32(e2));
}

VSL_F32V_TGT static inline __m256 f32v_fix_nan(__m256 res, __m256 x) {
	return _mm256_blendv_ps(res, _mm256_add_ps(x, x), _mm256_cmp_ps(x, x, _CMP_UNORD_Q));
}

VSL_F32V_TGT static inline __m256 f32v_exp_pair(__m256 x, __m256 *lo) {
	__m256 xc = _mm256_min_ps(_mm256_max_ps(x, K(-105.0f)), K(89.0f));
	__m256i k;
	__m256 rlo, perr;
	__m256 r = f32v_reduce(xc, &k, &rlo, 0.0f);
	__m256 p = f32v_expm1_red(r, rlo, &perr);
	__m256 t = _mm256_add_ps(p, K(1.0f));
	perr = _mm256_add_ps(perr, _mm256_add_ps(_mm256_sub_ps(K(1.0f), t), p));
	*lo = f32v_scale(perr, k);
	return f32v_scale(t, k);
}

VSL_F32V_TGT static inline __m256 f32v_exp(__m256 x) {
	__m256 xc = _mm256_min_ps(_mm256_max_ps(x, K(-105.0f)), K(89.0f));
	__m256i k;
	__m256 rlo, perr;
	__m256 r = f32v_reduce(xc, &k, &rlo, 0.0f);
	__m256 p = f32v_expm1_red(r, rlo, &perr);
	__m256 t = _mm256_add_ps(p, K(1.0f));
	perr = _mm256_add_ps(perr, _mm256_add_ps(_mm256_sub_ps(K(1.0f), t), p));
	return f32v_fix_nan(f32v_scale(_mm256_add_ps(t, perr), k), x);
}

// expm1 for x clamped to [-20, 18] as hi + *lo.
VSL_F32V_TGT static inline __m256 f32v_expm1_pair(__m256 xc, __m256 *lo) {
	__m256i k;
	__m256 rlo, perr;
	__m256 r = f32v_reduce(xc, &k, &rlo, 0.5f);
	__m256 p = f32v_expm1_red(r, rlo, &perr);
	__m256 s = f32v_pow2_i32(k);
	__m256 ps = _mm256_mul_ps(p, s);
	__m256 b = _mm256_sub_ps(s, K(1.0f));
	__m256 hi = _mm256_add_ps(ps, b);
	__m256 bb = _mm256_sub_ps(hi, ps);
	__m256 err = _mm256_add_ps(_mm256_sub_ps(ps, _mm256_sub_ps(hi, bb)), _mm256_sub_ps(b, bb));
	*lo = _mm256_fmadd_ps(perr, s, err);
	return hi;
}

VSL_F32V_TGT static inline __m256 f32v_expm1(__m256 x) {
	__m256 big = _mm256_cmp_ps(x, K(18.0f), _CMP_GT_OQ);
	__m256 xc = _mm256_max_ps(x, K(-20.0f));
	__m256 lo;
	__m256 hi = f32v_expm1_pair(_mm256_min_ps(xc, K(18.0f)), &lo);
	__m256 res = _mm256_add_ps(hi, lo);
	if (_mm256_movemask_ps(big) != 0) {
		res = _mm256_blendv_ps(res, f32v_exp(x), big);
	}
	res = _mm256_blendv_ps(res, x, _mm256_cmp_ps(x, _mm256_setzero_ps(), _CMP_EQ_OQ));
	return f32v_fix_nan(res, x);
}

VSL_F32V_TGT static inline __m256 f32v_log(__m256 x) {
	__m256 sub = _mm256_cmp_ps(x, K(1.17549435e-38f), _CMP_LT_OQ);
	__m256 xs = _mm256_blendv_ps(x, _mm256_mul_ps(x, K(33554432.0f)), sub);
	__m256i ix = _mm256_castps_si256(xs);
	__m256i k = _mm256_sub_epi32(_mm256_srli_epi32(ix, 23), KI(127));
	k = _mm256_sub_epi32(k, _mm256_and_si256(_mm256_castps_si256(sub), KI(25)));
	__m256i hm = _mm256_and_si256(ix, KI(0x7fffff));
	__m256i i = _mm256_and_si256(_mm256_add_epi32(hm, KI(0x4afb0d)), KI(0x800000));
	__m256 m = _mm256_castsi256_ps(_mm256_or_si256(hm, _mm256_xor_si256(i, KI(0x3f800000))));
	k = _mm256_add_epi32(k, _mm256_srli_epi32(i, 23));
	__m256 dk = _mm256_cvtepi32_ps(k);

	__m256 f = _mm256_sub_ps(m, K(1.0f));
	__m256 s = _mm256_div_ps(f, _mm256_add_ps(K(2.0f), f));
	__m256 z = _mm256_mul_ps(s, s);
	__m256 w = _mm256_mul_ps(z, z);
	__m256 t1 = _mm256_mul_ps(w, _mm256_fmadd_ps(w, K(2.222219843214978396e-01f),
		K(3.999999999940941908e-01f)));
	__m256 t2 = _mm256_mul_ps(z, _mm256_fmadd_ps(w, _mm256_fmadd_ps(w,
		K(1.818357216161805012e-01f), K(2.857142874366239149e-01f)),
		K(6.666666666666735130e-01f)));
	__m256 R = _mm256_add_ps(t2, t1);
	__m256 hfsq = _mm256_mul_ps(K(0.5f), _mm256_mul_ps(f, f));
	__m256 inner = _mm256_fmadd_ps(s, _mm256_add_ps(hfsq, R),
		_mm256_mul_ps(dk, K(9.0580006145e-06f)));
	__m256 res = _mm256_fmsub_ps(dk, K(6.9313812256e-01f),
		_mm256_sub_ps(_mm256_sub_ps(hfsq, inner), f));
	__m256 zero = _mm256_setzero_ps();
	__m256 inf = K(__builtin_inff());
	res = _mm256_blendv_ps(res, inf, _mm256_cmp_ps(x, inf, _CMP_EQ_OQ));
	res = _mm256_blendv_ps(res, K(-__builtin_inff()), _mm256_cmp_ps(x, zero, _CMP_EQ_OQ));
	res = _mm256_blendv_ps(res, K(__builtin_nanf("")), _mm256_cmp_ps(x, zero, _CMP_LT_OQ));
	return f32v_fix_nan(res, x);
}

VSL_F32V_TGT static inline __m256 f32v_log1p(__m256 x) {
	__m256 one = K(1.0f);
	__m256 u = _mm256_add_ps(one, x);
	__m256 c = _mm256_sub_ps(x, _mm256_sub_ps(u, one));
	__m256 res = _mm256_add_ps(f32v_log(u), _mm256_div_ps(c, u));
	__m256 inf = K(__builtin_inff());
	res = _mm256_blendv_ps(res, inf, _mm256_cmp_ps(x, inf, _CMP_EQ_OQ));
	res = _mm256_blendv_ps(res, K(-__builtin_inff()), _mm256_cmp_ps(x, K(-1.0f), _CMP_EQ_OQ));
	res = _mm256_blendv_ps(res, x, _mm256_cmp_ps(x, _mm256_setzero_ps(), _CMP_EQ_OQ));
	return f32v_fix_nan(res, x);
}

VSL_F32V_TGT static inline __m256 f32v_tanh(__m256 x) {
	__m256 signmask = K(-0.0f);
	__m256 a = _mm256_andnot_ps(signmask, x);
	__m256 ac = _mm256_min_ps(a, K(9.2f));
	__m256 ge1 = _mm256_cmp_ps(ac, K(1.0f), _CMP_GE_OQ);
	__m256 two_a = _mm256_add_ps(ac, ac);
	__m256 arg = _mm256_blendv_ps(_mm256_xor_ps(two_a, signmask), two_a, ge1);
	__m256 tlo;
	__m256 t = f32v_expm1_pair(arg, &tlo);
	__m256 two = K(2.0f);
	__m256 den = _mm256_add_ps(t, two);
	__m256 bb = _mm256_sub_ps(den, t);
	__m256 e = _mm256_add_ps(_mm256_add_ps(_mm256_sub_ps(t, _mm256_sub_ps(den, bb)),
		_mm256_sub_ps(two, bb)), tlo);
	__m256 num = _mm256_blendv_ps(_mm256_xor_ps(t, signmask), two, ge1);
	__m256 numlo = _mm256_andnot_ps(ge1, _mm256_xor_ps(tlo, signmask));
	__m256 q0 = _mm256_div_ps(num, den);
	__m256 inv = _mm256_rcp_ps(den);
	__m256 q = _mm256_mul_ps(_mm256_fnmadd_ps(q0, e, numlo), inv);
	q = _mm256_add_ps(q0, q);
	__m256 z = _mm256_blendv_ps(q, _mm256_sub_ps(K(1.0f), q), ge1);
	z = _mm256_blendv_ps(z, K(1.0f), _mm256_cmp_ps(a, K(9.2f), _CMP_GE_OQ));
	z = _mm256_or_ps(z, _mm256_and_ps(x, signmask));
	return f32v_fix_nan(z, x);
}

VSL_F32V_TGT static inline __m256 f32v_sigmoid(__m256 x) {
	__m256 signmask = K(-0.0f);
	__m256 one = K(1.0f);
	__m256 elo;
	__m256 e = f32v_exp_pair(_mm256_or_ps(x, signmask), &elo);
	__m256 den = _mm256_add_ps(one, e);
	__m256 bb = _mm256_sub_ps(den, one);
	__m256 err = _mm256_add_ps(_mm256_add_ps(_mm256_sub_ps(one, _mm256_sub_ps(den, bb)),
		_mm256_sub_ps(e, bb)), elo);
	__m256 nonneg = _mm256_cmp_ps(x, _mm256_setzero_ps(), _CMP_GE_OQ);
	__m256 num = _mm256_blendv_ps(e, one, nonneg);
	__m256 numlo = _mm256_andnot_ps(nonneg, elo);
	__m256 q0 = _mm256_div_ps(num, den);
	__m256 inv = _mm256_rcp_ps(den);
	__m256 q = _mm256_mul_ps(_mm256_fnmadd_ps(q0, err, numlo), inv);
	return f32v_fix_nan(_mm256_add_ps(q0, q), x);
}

#define VSL_F32V_DEFINE(name, fn) \
	VSL_F32V_TGT static void vsl_f32v_##name##_avx2(int n, float *dst, const float *x) { \
		int i = 0; \
		for (; i + 8 <= n; i += 8) { \
			_mm256_storeu_ps(dst + i, fn(_mm256_loadu_ps(x + i))); \
		} \
		if (i < n) { \
			float buf[8] = {0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f}; \
			int rem = n - i; \
			for (int j = 0; j < rem; j++) { \
				buf[j] = x[i + j]; \
			} \
			_mm256_storeu_ps(buf, fn(_mm256_loadu_ps(buf))); \
			for (int j = 0; j < rem; j++) { \
				dst[i + j] = buf[j]; \
			} \
		} \
	}

VSL_F32V_DEFINE(exp, f32v_exp)
VSL_F32V_DEFINE(expm1, f32v_expm1)
VSL_F32V_DEFINE(log, f32v_log)
VSL_F32V_DEFINE(log1p, f32v_log1p)
VSL_F32V_DEFINE(tanh, f32v_tanh)
VSL_F32V_DEFINE(sigmoid, f32v_sigmoid)

#define VSL_F32V_DISPATCH(name) \
	int vsl_f32v_##name##_dispatch(int n, float *dst, const float *x) { \
		if (!vsl_f32v_supported()) { \
			return 0; \
		} \
		vsl_f32v_##name##_avx2(n, dst, x); \
		return 1; \
	}
#else
#define VSL_F32V_DISPATCH(name) \
	int vsl_f32v_##name##_dispatch(int n, float *dst, const float *x) { \
		(void)n; \
		(void)dst; \
		(void)x; \
		return 0; \
	}
#endif

int vsl_f32v_available(void) {
#if defined(VSL_F32V_AVX2)
	return vsl_f32v_supported();
#else
	return 0;
#endif
}

VSL_F32V_DISPATCH(exp)
VSL_F32V_DISPATCH(expm1)
VSL_F32V_DISPATCH(log)
VSL_F32V_DISPATCH(log1p)
VSL_F32V_DISPATCH(tanh)
VSL_F32V_DISPATCH(sigmoid)
