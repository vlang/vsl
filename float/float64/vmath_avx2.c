// Vectorized exp, expm1, log, log1p, tanh and sigmoid for contiguous float64
// slices, with runtime CPUID dispatch (AVX2 + FMA).
//
// The algorithms are written for this project:
//   * exp/expm1: Cody-Waite range reduction x = k*ln2 + r, |r| <= ln2/2, a
//     Taylor polynomial for expm1(r) (truncation error < 1e-19), and a
//     two-step power-of-two scaling so subnormal results round once.
//   * log: the argument reduction and the s = f/(2+f) rational form with the
//     minimax coefficients Lg1..Lg7 of FreeBSD msun e_log.c
//     (Copyright (C) 1993 by Sun Microsystems, Inc.; permission to use, copy,
//     modify, and distribute this software is freely granted, provided that
//     this notice is preserved).
//   * tanh: FreeBSD msun s_tanh.c identities built on the vector expm1.
// Targets <= 2 ulp; the accuracy sweep in vmath_test.v measures it.

#include <stddef.h>
#include <stdint.h>
#include <string.h>

#if (defined(__GNUC__) || defined(__clang__)) && !defined(__TINYC__) \
	&& (defined(__x86_64__) || defined(__i386__))
#include <immintrin.h>
#define VSL_F64V_AVX2 1
#define VSL_F64V_TGT __attribute__((target("avx2,fma")))

static int vsl_f64v_supported(void) {
	__builtin_cpu_init();
	return __builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma");
}

#define K(x) _mm256_set1_pd(x)

// r^2 * q(r) with q = sum r^j/(j+2)!, Taylor through r^14 (|r| <= 0.35),
// evaluated with Estrin's scheme to shorten the dependency chain.
VSL_F64V_TGT static inline __m256d f64v_expm1_w14(__m256d r) {
	__m256d r2 = _mm256_mul_pd(r, r);
	__m256d e0_0 = _mm256_fmadd_pd(K((1.0 / 6.0)), r, K(0.5));
	__m256d e0_1 = _mm256_fmadd_pd(K((1.0 / 120.0)), r, K((1.0 / 24.0)));
	__m256d e0_2 = _mm256_fmadd_pd(K((1.0 / 5040.0)), r, K((1.0 / 720.0)));
	__m256d e0_3 = _mm256_fmadd_pd(K((1.0 / 362880.0)), r, K((1.0 / 40320.0)));
	__m256d e0_4 = _mm256_fmadd_pd(K((1.0 / 39916800.0)), r, K((1.0 / 3628800.0)));
	__m256d e0_5 = _mm256_fmadd_pd(K((1.0 / 6227020800.0)), r, K((1.0 / 479001600.0)));
	__m256d e1_0 = _mm256_fmadd_pd(e0_1, r2, e0_0);
	__m256d e1_1 = _mm256_fmadd_pd(e0_3, r2, e0_2);
	__m256d e1_2 = _mm256_fmadd_pd(e0_5, r2, e0_4);
	__m256d r4 = _mm256_mul_pd(r2, r2);
	__m256d e2_0 = _mm256_fmadd_pd(e1_1, r4, e1_0);
	__m256d e2_1 = _mm256_fmadd_pd(K((1.0 / 87178291200.0)), r4, e1_2);
	__m256d r8 = _mm256_mul_pd(r4, r4);
	__m256d e3_0 = _mm256_fmadd_pd(e2_1, r8, e2_0);
	return _mm256_mul_pd(r2, e3_0);
}

// Same through r^16 (|r| <= 0.5).
VSL_F64V_TGT static inline __m256d f64v_expm1_w16(__m256d r) {
	__m256d r2 = _mm256_mul_pd(r, r);
	__m256d e0_0 = _mm256_fmadd_pd(K((1.0 / 6.0)), r, K(0.5));
	__m256d e0_1 = _mm256_fmadd_pd(K((1.0 / 120.0)), r, K((1.0 / 24.0)));
	__m256d e0_2 = _mm256_fmadd_pd(K((1.0 / 5040.0)), r, K((1.0 / 720.0)));
	__m256d e0_3 = _mm256_fmadd_pd(K((1.0 / 362880.0)), r, K((1.0 / 40320.0)));
	__m256d e0_4 = _mm256_fmadd_pd(K((1.0 / 39916800.0)), r, K((1.0 / 3628800.0)));
	__m256d e0_5 = _mm256_fmadd_pd(K((1.0 / 6227020800.0)), r, K((1.0 / 479001600.0)));
	__m256d e0_6 = _mm256_fmadd_pd(K((1.0 / 1307674368000.0)), r, K((1.0 / 87178291200.0)));
	__m256d e1_0 = _mm256_fmadd_pd(e0_1, r2, e0_0);
	__m256d e1_1 = _mm256_fmadd_pd(e0_3, r2, e0_2);
	__m256d e1_2 = _mm256_fmadd_pd(e0_5, r2, e0_4);
	__m256d e1_3 = _mm256_fmadd_pd(K((1.0 / 20922789888000.0)), r2, e0_6);
	__m256d r4 = _mm256_mul_pd(r2, r2);
	__m256d e2_0 = _mm256_fmadd_pd(e1_1, r4, e1_0);
	__m256d e2_1 = _mm256_fmadd_pd(e1_3, r4, e1_2);
	__m256d r8 = _mm256_mul_pd(r4, r4);
	__m256d e3_0 = _mm256_fmadd_pd(e2_1, r8, e2_0);
	return _mm256_mul_pd(r2, e3_0);
}

// Reduces x to r + rlo with x = k*ln2 + r + rlo; returns r, stores the
// rounding residue of r in *rlo and k (as int32 x4) in *k32.
VSL_F64V_TGT static inline __m256d f64v_reduce(__m256d x, __m128i *k32, __m256d *rlo,
	double no_reduce_below) {
	__m256d kf = _mm256_round_pd(_mm256_mul_pd(x, K(1.4426950408889634074)),
		_MM_FROUND_TO_NEAREST_INT | _MM_FROUND_NO_EXC);
	__m256d small = _mm256_cmp_pd(_mm256_andnot_pd(K(-0.0), x), K(no_reduce_below), _CMP_LT_OQ);
	kf = _mm256_andnot_pd(small, kf);
	__m256d rh = _mm256_fnmadd_pd(kf, K(6.93147180369123816490e-01), x);
	__m256d r = _mm256_fnmadd_pd(kf, K(1.90821492927058770002e-10), rh);
	*rlo = _mm256_fnmadd_pd(kf, K(1.90821492927058770002e-10), _mm256_sub_pd(rh, r));
	*k32 = _mm256_cvtpd_epi32(kf);
	return r;
}

// expm1(r + rlo) as p + perr (an unevaluated sum): p = fl(r + w) with w the
// r^2 polynomial part, perr the exact rounding residue plus the
// (1 + p) * rlo reduction correction.
VSL_F64V_TGT static inline __m256d f64v_expm1_red(__m256d r, __m256d rlo, __m256d *perr, int long_poly) {
	__m256d w = long_poly ? f64v_expm1_w16(r) : f64v_expm1_w14(r);
	__m256d p = _mm256_add_pd(r, w);
	*perr = _mm256_add_pd(_mm256_add_pd(_mm256_sub_pd(r, p), w), _mm256_fmadd_pd(p, rlo, rlo));
	return p;
}

VSL_F64V_TGT static inline __m256d f64v_pow2_i32(__m128i e) {
	__m256i e64 = _mm256_cvtepi32_epi64(_mm_add_epi32(e, _mm_set1_epi32(1023)));
	return _mm256_castsi256_pd(_mm256_slli_epi64(e64, 52));
}

// t * 2^k for k in [-1076, 1024]. Moderate k (the common case) is a single
// multiply; otherwise the power is split in two so a subnormal result is
// rounded only once by the final multiply.
VSL_F64V_TGT static inline __m256d f64v_scale(__m256d t, __m128i k32) {
	__m128i big = _mm_cmpgt_epi32(_mm_abs_epi32(k32), _mm_set1_epi32(1000));
	if (_mm_testz_si128(big, big)) {
		return _mm256_mul_pd(t, f64v_pow2_i32(k32));
	}
	__m128i e1 = _mm_srai_epi32(k32, 1);
	__m128i e2 = _mm_sub_epi32(k32, e1);
	return _mm256_mul_pd(_mm256_mul_pd(t, f64v_pow2_i32(e1)), f64v_pow2_i32(e2));
}

VSL_F64V_TGT static inline __m256d f64v_fix_nan(__m256d res, __m256d x) {
	return _mm256_blendv_pd(res, _mm256_add_pd(x, x), _mm256_cmp_pd(x, x, _CMP_UNORD_Q));
}

// e^x as an unevaluated sum hi + *lo (|lo| <= ulp(hi)); nan-unsafe, callers
// fix NaN lanes.
VSL_F64V_TGT static inline __m256d f64v_exp_pair(__m256d x, __m256d *lo) {
	__m256d xc = _mm256_min_pd(_mm256_max_pd(x, K(-746.0)), K(710.0));
	__m128i k;
	__m256d rlo, perr;
	__m256d r = f64v_reduce(xc, &k, &rlo, 0.0);
	__m256d p = f64v_expm1_red(r, rlo, &perr, 0);
	__m256d t = _mm256_add_pd(p, K(1.0));
	perr = _mm256_add_pd(perr, _mm256_add_pd(_mm256_sub_pd(K(1.0), t), p));
	*lo = f64v_scale(perr, k);
	return f64v_scale(t, k);
}

VSL_F64V_TGT static inline __m256d f64v_exp(__m256d x) {
	__m256d xc = _mm256_min_pd(_mm256_max_pd(x, K(-746.0)), K(710.0));
	__m128i k;
	__m256d rlo, perr;
	__m256d r = f64v_reduce(xc, &k, &rlo, 0.0);
	__m256d p = f64v_expm1_red(r, rlo, &perr, 0);
	__m256d t = _mm256_add_pd(p, K(1.0));
	perr = _mm256_add_pd(perr, _mm256_add_pd(_mm256_sub_pd(K(1.0), t), p));
	return f64v_fix_nan(f64v_scale(_mm256_add_pd(t, perr), k), x);
}

// expm1 for x clamped to [-50, 38] as an unevaluated sum hi + *lo, where
// |lo| <= ulp(hi). k = 0 is forced for |x| < 0.5 so the polynomial covers
// |r| <= 0.5 and small arguments never see cancellation.
VSL_F64V_TGT static inline __m256d f64v_expm1_pair(__m256d xc, __m256d *lo) {
	__m128i k;
	__m256d rlo, perr;
	__m256d r = f64v_reduce(xc, &k, &rlo, 0.5);
	__m256d p = f64v_expm1_red(r, rlo, &perr, 1);
	__m256d s = f64v_pow2_i32(k);
	__m256d ps = _mm256_mul_pd(p, s);
	__m256d b = _mm256_sub_pd(s, K(1.0));
	__m256d hi = _mm256_add_pd(ps, b);
	__m256d bb = _mm256_sub_pd(hi, ps);
	__m256d err = _mm256_add_pd(_mm256_sub_pd(ps, _mm256_sub_pd(hi, bb)), _mm256_sub_pd(b, bb));
	*lo = _mm256_fmadd_pd(perr, s, err);
	return hi;
}

VSL_F64V_TGT static inline __m256d f64v_expm1(__m256d x) {
	__m256d big = _mm256_cmp_pd(x, K(38.0), _CMP_GT_OQ);
	__m256d xc = _mm256_max_pd(x, K(-50.0));
	__m256d lo;
	__m256d hi = f64v_expm1_pair(_mm256_min_pd(xc, K(38.0)), &lo);
	__m256d res = _mm256_add_pd(hi, lo);
	if (_mm256_movemask_pd(big) != 0) {
		// e^x - 1 == e^x at this magnitude: reuse the exp pipeline.
		res = _mm256_blendv_pd(res, f64v_exp(x), big);
	}
	res = _mm256_blendv_pd(res, x, _mm256_cmp_pd(x, _mm256_setzero_pd(), _CMP_EQ_OQ));
	return f64v_fix_nan(res, x);
}

VSL_F64V_TGT static inline __m256d f64v_log(__m256d x) {
	__m256i bits = _mm256_castpd_si256(x);
	// Subnormals: scale by 2^54 and compensate in k.
	__m256d sub = _mm256_cmp_pd(x, K(2.2250738585072014e-308), _CMP_LT_OQ);
	__m256d xs = _mm256_blendv_pd(x, _mm256_mul_pd(x, K(18014398509481984.0)), sub);
	bits = _mm256_castpd_si256(xs);
	__m256i hx = _mm256_srli_epi64(bits, 32);
	__m256i kk = _mm256_sub_epi64(_mm256_srli_epi64(hx, 20), _mm256_set1_epi64x(1023));
	kk = _mm256_sub_epi64(kk, _mm256_castpd_si256(_mm256_and_pd(sub,
		_mm256_castsi256_pd(_mm256_set1_epi64x(54)))));
	__m256i hm = _mm256_and_si256(hx, _mm256_set1_epi64x(0xfffff));
	__m256i i = _mm256_and_si256(_mm256_add_epi64(hm, _mm256_set1_epi64x(0x95f64)),
		_mm256_set1_epi64x(0x100000));
	__m256i newhi = _mm256_or_si256(hm, _mm256_xor_si256(i, _mm256_set1_epi64x(0x3ff00000)));
	__m256i lo32 = _mm256_and_si256(bits, _mm256_set1_epi64x(0xffffffffLL));
	__m256d m = _mm256_castsi256_pd(_mm256_or_si256(_mm256_slli_epi64(newhi, 32), lo32));
	kk = _mm256_add_epi64(kk, _mm256_srli_epi64(i, 20));
	// int64 -> double for small k via the 2^52+2^51 magic constant.
	const __m256i magic_i = _mm256_set1_epi64x(0x4338000000000000LL);
	__m256d dk = _mm256_sub_pd(_mm256_castsi256_pd(_mm256_add_epi64(kk, magic_i)),
		_mm256_castsi256_pd(magic_i));

	__m256d f = _mm256_sub_pd(m, K(1.0));
	__m256d s = _mm256_div_pd(f, _mm256_add_pd(K(2.0), f));
	__m256d z = _mm256_mul_pd(s, s);
	__m256d w = _mm256_mul_pd(z, z);
	__m256d t1 = _mm256_mul_pd(w, _mm256_fmadd_pd(w, _mm256_fmadd_pd(w, K(1.531383769920937332e-01),
		K(2.222219843214978396e-01)), K(3.999999999940941908e-01)));
	__m256d t2 = _mm256_mul_pd(z, _mm256_fmadd_pd(w, _mm256_fmadd_pd(w, _mm256_fmadd_pd(w,
		K(1.479819860511658591e-01), K(1.818357216161805012e-01)),
		K(2.857142874366239149e-01)), K(6.666666666666735130e-01)));
	__m256d R = _mm256_add_pd(t2, t1);
	__m256d hfsq = _mm256_mul_pd(K(0.5), _mm256_mul_pd(f, f));
	// dk*ln2_hi - ((hfsq - (s*(hfsq+R) + dk*ln2_lo)) - f)
	__m256d inner = _mm256_fmadd_pd(s, _mm256_add_pd(hfsq, R),
		_mm256_mul_pd(dk, K(1.90821492927058770002e-10)));
	__m256d res = _mm256_sub_pd(_mm256_mul_pd(dk, K(6.93147180369123816490e-01)),
		_mm256_sub_pd(_mm256_sub_pd(hfsq, inner), f));
	// Special values.
	__m256d zero = _mm256_setzero_pd();
	__m256d inf = K(__builtin_inf());
	res = _mm256_blendv_pd(res, inf, _mm256_cmp_pd(x, inf, _CMP_EQ_OQ));
	res = _mm256_blendv_pd(res, K(-__builtin_inf()), _mm256_cmp_pd(x, zero, _CMP_EQ_OQ));
	res = _mm256_blendv_pd(res, K(__builtin_nan("")), _mm256_cmp_pd(x, zero, _CMP_LT_OQ));
	return f64v_fix_nan(res, x);
}

VSL_F64V_TGT static inline __m256d f64v_log1p(__m256d x) {
	__m256d one = K(1.0);
	__m256d u = _mm256_add_pd(one, x);
	__m256d c = _mm256_sub_pd(x, _mm256_sub_pd(u, one));
	__m256d lu = f64v_log(u);
	__m256d res = _mm256_add_pd(lu, _mm256_div_pd(c, u));
	__m256d inf = K(__builtin_inf());
	__m256d zero = _mm256_setzero_pd();
	res = _mm256_blendv_pd(res, inf, _mm256_cmp_pd(x, inf, _CMP_EQ_OQ));
	res = _mm256_blendv_pd(res, K(-__builtin_inf()), _mm256_cmp_pd(x, K(-1.0), _CMP_EQ_OQ));
	res = _mm256_blendv_pd(res, x, _mm256_cmp_pd(x, zero, _CMP_EQ_OQ));
	return f64v_fix_nan(res, x);
}

VSL_F64V_TGT static inline __m256d f64v_tanh(__m256d x) {
	__m256d signmask = K(-0.0);
	__m256d a = _mm256_andnot_pd(signmask, x);
	__m256d ac = _mm256_min_pd(a, K(22.0));
	__m256d ge1 = _mm256_cmp_pd(ac, K(1.0), _CMP_GE_OQ);
	__m256d two_a = _mm256_add_pd(ac, ac);
	__m256d arg = _mm256_blendv_pd(_mm256_xor_pd(two_a, signmask), two_a, ge1);
	__m256d tlo;
	__m256d t = f64v_expm1_pair(arg, &tlo);
	// a < 1: z = -t / (t + 2); a >= 1: z = 1 - 2 / (t + 2), t = t + tlo.
	__m256d two = K(2.0);
	__m256d den = _mm256_add_pd(t, two);
	// den + e = t + 2 exactly (two-sum), plus the tail tlo.
	__m256d bb = _mm256_sub_pd(den, t);
	__m256d e = _mm256_add_pd(_mm256_add_pd(_mm256_sub_pd(t, _mm256_sub_pd(den, bb)),
		_mm256_sub_pd(two, bb)), tlo);
	__m256d num = _mm256_blendv_pd(_mm256_xor_pd(t, signmask), two, ge1);
	__m256d numlo = _mm256_andnot_pd(ge1, _mm256_xor_pd(tlo, signmask));
	__m256d q0 = _mm256_div_pd(num, den);
	__m256d inv = _mm256_cvtps_pd(_mm_rcp_ps(_mm256_cvtpd_ps(den)));
	__m256d q = _mm256_mul_pd(_mm256_fnmadd_pd(q0, e, numlo), inv);
	q = _mm256_add_pd(q0, q);
	__m256d z = _mm256_blendv_pd(q, _mm256_sub_pd(K(1.0), q), ge1);
	z = _mm256_blendv_pd(z, K(1.0), _mm256_cmp_pd(a, K(22.0), _CMP_GE_OQ));
	z = _mm256_or_pd(z, _mm256_and_pd(x, signmask));
	return f64v_fix_nan(z, x);
}

VSL_F64V_TGT static inline __m256d f64v_sigmoid(__m256d x) {
	__m256d signmask = K(-0.0);
	__m256d one = K(1.0);
	__m256d elo;
	__m256d e = f64v_exp_pair(_mm256_or_pd(x, signmask), &elo);
	// x >= 0: 1 / (1 + e); x < 0: e / (1 + e), with e = exp(-|x|) <= 1.
	__m256d den = _mm256_add_pd(one, e);
	__m256d bb = _mm256_sub_pd(den, one);
	__m256d err = _mm256_add_pd(_mm256_add_pd(_mm256_sub_pd(one, _mm256_sub_pd(den, bb)),
		_mm256_sub_pd(e, bb)), elo);
	__m256d nonneg = _mm256_cmp_pd(x, _mm256_setzero_pd(), _CMP_GE_OQ);
	__m256d num = _mm256_blendv_pd(e, one, nonneg);
	__m256d numlo = _mm256_andnot_pd(nonneg, elo);
	__m256d q0 = _mm256_div_pd(num, den);
	__m256d inv = _mm256_cvtps_pd(_mm_rcp_ps(_mm256_cvtpd_ps(den)));
	__m256d q = _mm256_mul_pd(_mm256_fnmadd_pd(q0, err, numlo), inv);
	return f64v_fix_nan(_mm256_add_pd(q0, q), x);
}

#define VSL_F64V_DEFINE(name, fn) \
	VSL_F64V_TGT static void vsl_f64v_##name##_avx2(int n, double *dst, const double *x) { \
		int i = 0; \
		for (; i + 4 <= n; i += 4) { \
			_mm256_storeu_pd(dst + i, fn(_mm256_loadu_pd(x + i))); \
		} \
		if (i < n) { \
			double buf[4] = {0.0, 0.0, 0.0, 0.0}; \
			int rem = n - i; \
			for (int j = 0; j < rem; j++) { \
				buf[j] = x[i + j]; \
			} \
			_mm256_storeu_pd(buf, fn(_mm256_loadu_pd(buf))); \
			for (int j = 0; j < rem; j++) { \
				dst[i + j] = buf[j]; \
			} \
		} \
	}

VSL_F64V_DEFINE(exp, f64v_exp)
VSL_F64V_DEFINE(expm1, f64v_expm1)
VSL_F64V_DEFINE(log, f64v_log)
VSL_F64V_DEFINE(log1p, f64v_log1p)
VSL_F64V_DEFINE(tanh, f64v_tanh)
VSL_F64V_DEFINE(sigmoid, f64v_sigmoid)

#define VSL_F64V_DISPATCH(name) \
	int vsl_f64v_##name##_dispatch(int n, double *dst, const double *x) { \
		if (!vsl_f64v_supported()) { \
			return 0; \
		} \
		vsl_f64v_##name##_avx2(n, dst, x); \
		return 1; \
	}
#else
#define VSL_F64V_DISPATCH(name) \
	int vsl_f64v_##name##_dispatch(int n, double *dst, const double *x) { \
		(void)n; \
		(void)dst; \
		(void)x; \
		return 0; \
	}
#endif

int vsl_f64v_available(void) {
#if defined(VSL_F64V_AVX2)
	return vsl_f64v_supported();
#else
	return 0;
#endif
}

VSL_F64V_DISPATCH(exp)
VSL_F64V_DISPATCH(expm1)
VSL_F64V_DISPATCH(log)
VSL_F64V_DISPATCH(log1p)
VSL_F64V_DISPATCH(tanh)
VSL_F64V_DISPATCH(sigmoid)
