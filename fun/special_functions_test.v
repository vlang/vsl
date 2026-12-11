module fun

import math
import math.complex as cmplx

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_chebyshev_series_evaluation() {
	series := ChebSeries{
		c:     [0.0, 1.0]
		order: 1
		a:     -1.0
		b:     1.0
	}
	value, estimate := series.eval_e(0.5)
	assert_close(value, 0.5, 1e-14)
	assert estimate >= 0.0
}

fn test_trigonometric_approximations() {
	s, s_err := sin_e(math.pi / 6.0)
	c, c_err := cos_e(math.pi / 3.0)
	assert_close(sin(math.pi / 6.0), 0.5, 1e-14)
	assert_close(cos(math.pi / 3.0), 0.5, 1e-14)
	assert_close(s, 0.5, 1e-14)
	assert_close(c, 0.5, 1e-14)
	assert s_err >= 0.0
	assert c_err >= 0.0
}

fn test_error_functions() {
	assert_close(erf(0.5), 0.5204998778130465, 1e-14)
	assert_close(erfc(0.5), 0.4795001221869535, 1e-14)
	assert_close(erf(0.5) + erfc(0.5), 1.0, 1e-15)
}

fn test_fibonacci_function() {
	assert fib(0) == 0
	assert fib(1) == 1
	assert fib(10) == 55
	assert fib(20) == 6765
}

fn test_gamma_and_log_gamma_functions() {
	assert_close(gamma(0.5), math.sqrt(math.pi), 1e-14)
	assert_close(gamma(5.0), 24.0, 1e-13)
	assert_close(log_gamma(5.0), math.log(24.0), 1e-14)
	log_abs, sign := log_gamma_sign(-0.5)
	assert_close(log_abs, math.log(2.0 * math.sqrt(math.pi)), 1e-14)
	assert sign == -1
}

fn test_digamma_and_psi_functions() {
	known := -0.5772156649015329
	assert_close(digamma(1.0), known, 1e-14)
	assert_close(psi(1.0), known, 1e-14)
	assert_close(digamma(0.5), -1.9635100260214235, 1e-13)
	assert_close(digamma(1.5), 0.03648997397857652, 1e-13)
	// The recurrence psi(x + 1) - psi(x) = 1/x holds on both sides of the s >= 10 series switch.
	for x in [0.5, 3.3, 7.3, 9.9, 10.5, 25.0] {
		assert_close(digamma(x + 1.0) - digamma(x), 1.0 / x, 1e-13)
	}
}

fn test_hypot_functions() {
	assert_close(hypot(3.0, 4.0), 5.0, 1e-15)
	value, estimate := hypot_e(3.0, 4.0)
	assert_close(value, 5.0, 1e-15)
	assert estimate >= 0.0
}

fn test_modified_bessel_functions() {
	assert_close(bessel_i0(0.0), 1.0, 1e-14)
	assert_close(bessel_i1(1.0), 0.565159103992485, 1e-14)
	assert_close(bessel_in(2, 1.0), 0.1357476697670383, 1e-13)
	assert_close(bessel_k0(1.0), 0.4210244382407083, 1e-14)
	assert_close(bessel_k1(1.0), 0.6019072301972346, 1e-14)
	assert_close(bessel_kn(2, 1.0), 1.6248388986351774, 1e-13)
}

fn test_bessel_j0_error_estimate_reports_value_and_nonnegative_error() {
	for x in [0.0, 1.0, 10.0, 1000.0] {
		estimate := bessel_j0_e(x)
		assert estimate.abs_error >= 0.0
		assert !math.is_nan(estimate.abs_error)
		assert !math.is_inf(estimate.abs_error, 0)
	}
	assert_close(bessel_j0_e(0.0).value, 1.0, 0.0)
	assert_close(bessel_j0_e(1.0).value, 0.7651976865579666, 1e-14)
	assert_close(bessel_j0_e(10.0).value, -0.24593576445134835, 1e-14)
	assert_close(bessel_j0_e(1000.0).value, 0.02478668615242017, 1e-12)
}

fn test_bessel_j0_error_estimate_handles_non_finite_inputs() {
	infinite := bessel_j0_e(math.inf(1))
	assert infinite.value == 0.0
	assert infinite.abs_error == 0.0
	nan_value := bessel_j0_e(math.nan())
	assert math.is_nan(nan_value.value)
	assert math.is_nan(nan_value.abs_error)
}

fn test_bessel_j1_error_estimate_reports_value_and_nonnegative_error() {
	for x in [0.0, 1.0, 10.0, 1000.0] {
		estimate := bessel_j1_e(x)
		assert estimate.abs_error >= 0.0
		assert !math.is_nan(estimate.abs_error)
		assert !math.is_inf(estimate.abs_error, 0)
	}
	assert_close(bessel_j1_e(0.0).value, 0.0, 0.0)
	assert_close(bessel_j1_e(1.0).value, 0.4400505857449335, 1e-14)
	assert_close(bessel_j1_e(10.0).value, 0.04347274616886144, 1e-14)
	assert_close(bessel_j1_e(1000.0).value, 0.004728311907089523, 1e-14)
}

fn test_bessel_j1_error_estimate_handles_non_finite_inputs() {
	infinite := bessel_j1_e(math.inf(1))
	assert infinite.value == 0.0
	assert infinite.abs_error == 0.0
	nan_value := bessel_j1_e(math.nan())
	assert math.is_nan(nan_value.value)
	assert math.is_nan(nan_value.abs_error)
}

fn test_spherical_bessel_reference_values() {
	assert_close(spherical_bessel_jn(0, 1.0), 0.8414709848078965, 1e-15)
	assert_close(spherical_bessel_jn(1, 1.0), 0.30116867893975674, 1e-15)
	assert_close(spherical_bessel_jn(2, 1.0), 0.06203505201137386, 2e-15)
	assert_close(spherical_bessel_jn(2, 2.0), 0.1984479490571466, 2e-15)
	assert_close(spherical_bessel_jn(2, 3.0), 0.29863749707573356, 2e-15)
	// Small-argument series branch (|x| < 1) must use the (2n+1)!! normalization.
	assert_close(spherical_bessel_jn(2, 0.1), 0.00066619060844556871, 1e-15)
	assert_close(spherical_bessel_jn(2, 0.5), 0.016371106607993413, 1e-15)
	assert_close(spherical_bessel_jn(2, 0.9), 0.050945154668579682, 1e-15)
	assert_close(spherical_bessel_jn(3, 0.5), 0.0011740354438675573, 1e-15)
	assert_close(spherical_bessel_jn(5, 0.5), 2.9774668754574456e-6, 1e-15)
	assert_close(spherical_bessel_yn(0, 1.0), -0.5403023058681398, 1e-15)
	assert_close(spherical_bessel_yn(1, 1.0), -1.3817732906760363, 2e-15)
	assert_close(spherical_bessel_yn(2, 1.0), -3.605017566159969, 3e-15)
	assert_close(spherical_bessel_yn(2, 2.0), -0.7339914246876541, 2e-15)
	assert_close(spherical_bessel_yn(2, 3.0), -0.26703833526449916, 2e-15)
	assert_close(spherical_bessel_jn(8, 0.5), 1.1261439602121288724e-10, 2e-25)
}

fn test_spherical_modified_bessel_reference_values() {
	assert_close(spherical_bessel_in(0, 1.0), math.sinh(1.0), 1e-15)
	assert_close(spherical_bessel_in(1, 1.0), math.cosh(1.0) - math.sinh(1.0), 1e-15)
	assert_close(spherical_bessel_in(0, 2.0), math.sinh(2.0) / 2.0, 1e-15)
	assert_close(spherical_bessel_in(2, 1.0), math.sinh(1.0) - 3.0 * (math.cosh(1.0) -
		math.sinh(1.0)), 1e-15)
	assert_close(spherical_bessel_kn(0, 1.0), math.exp(-1.0), 1e-15)
	assert_close(spherical_bessel_kn(1, 1.0), 2.0 * math.exp(-1.0), 1e-15)
	assert_close(spherical_bessel_kn(2, 1.0), 7.0 * math.exp(-1.0), 1e-15)
	assert_close(spherical_bessel_kn(3, 2.0), math.exp(-2.0) * (15.0 / 16.0 + 15.0 / 8.0 +
		6.0 / 4.0 + 1.0 / 2.0), 1e-15)
}

fn test_spherical_modified_bessel_recurrence_and_wronskian() {
	x := 3.0
	for n in 1 .. 8 {
		i_previous := spherical_bessel_in(n - 1, x)
		i_current := spherical_bessel_in(n, x)
		i_next := spherical_bessel_in(n + 1, x)
		assert_close(i_next, i_previous - f64(2 * n + 1) / x * i_current, 2e-14)

		k_previous := spherical_bessel_kn(n - 1, x)
		k_current := spherical_bessel_kn(n, x)
		k_next := spherical_bessel_kn(n + 1, x)
		assert_close(k_next, k_previous + f64(2 * n + 1) / x * k_current, 2e-14)

		assert_close(i_current * k_previous + i_previous * k_current, 1.0 / (x * x), 1e-13)
	}
}

fn test_spherical_modified_bessel_domains() {
	assert_close(spherical_bessel_in(3, -2.0), -spherical_bessel_in(3, 2.0), 1e-15)
	assert_close(spherical_bessel_in(4, -2.0), spherical_bessel_in(4, 2.0), 1e-15)
	assert spherical_bessel_in(0, 0.0) == 1.0
	assert spherical_bessel_in(4, 0.0) == 0.0
	assert math.is_inf(spherical_bessel_in(0, math.inf(1)), 1)
	assert math.is_inf(spherical_bessel_kn(2, 0.0), 1)
	assert spherical_bessel_kn(2, math.inf(1)) == 0.0
	assert math.is_nan(spherical_bessel_kn(1, -1.0))
	assert math.is_nan(spherical_bessel_in(-1, 1.0))
	assert math.is_nan(spherical_bessel_kn(-1, 1.0))
	assert math.is_nan(spherical_bessel_in(1, math.nan()))
	assert math.is_nan(spherical_bessel_kn(1, math.nan()))
}

fn test_spherical_bessel_recurrence_and_domains() {
	x := 3.0
	for n in 1 .. 8 {
		j_previous := spherical_bessel_jn(n - 1, x)
		j_current := spherical_bessel_jn(n, x)
		j_next := spherical_bessel_jn(n + 1, x)
		assert_close(j_next, f64(2 * n + 1) / x * j_current - j_previous, 2e-15)

		y_previous := spherical_bessel_yn(n - 1, x)
		y_current := spherical_bessel_yn(n, x)
		y_next := spherical_bessel_yn(n + 1, x)
		assert_close(y_next, f64(2 * n + 1) / x * y_current - y_previous, 2e-15)
	}
	assert_close(spherical_bessel_jn(3, -2.0), -spherical_bessel_jn(3, 2.0), 1e-15)
	assert_close(spherical_bessel_jn(4, -2.0), spherical_bessel_jn(4, 2.0), 1e-15)
	assert spherical_bessel_jn(0, 0.0) == 1.0
	assert spherical_bessel_jn(4, 0.0) == 0.0
	assert math.is_inf(spherical_bessel_yn(2, 0.0), -1)
	assert spherical_bessel_jn(2, math.inf(1)) == 0.0
	assert spherical_bessel_yn(2, math.inf(1)) == 0.0
	assert math.is_nan(spherical_bessel_jn(-1, 1.0))
	assert math.is_nan(spherical_bessel_yn(-1, 1.0))
	assert math.is_nan(spherical_bessel_yn(1, -1.0))
	assert math.is_nan(spherical_bessel_jn(1, math.nan()))
}

fn test_complex_gamma_and_log_gamma() {
	z := cmplx.complex(1.0, 0.0)
	g := cgamma(z)
	lg := clog_gamma(z)
	assert_close(g.re, 1.0, 1e-14)
	assert_close(g.im, 0.0, 1e-14)
	assert_close(lg.re, 0.0, 1e-14)
	assert_close(lg.im, 0.0, 1e-14)
}

fn test_inverse_error_functions_reference_values() {
	assert_close(erf_inv(0.5), 0.4769362762044699, 2e-15)
	assert_close(erf_inv(0.9), 1.163087153676674, 2e-15)
	assert_close(erf_inv(-0.9), -1.163087153676674, 2e-15)
	assert_close(erfc_inv(0.1), 1.163087153676674, 2e-15)
	assert_close(erfc_inv(1e-10), 4.572824967389485, 2e-14)
	assert_close(erfc_inv(1e-100), 15.065574702592645, 2e-14)
	assert_close(erfc_inv(1e-300), 26.209469960516124, 2e-14)
	assert_close(erfc_inv(5e-324), 27.213293210812946, 2e-14)
	assert_close(erfc_inv(0.9999999999999998), 1.967819075360828e-16, 1e-30)
}

fn test_inverse_error_functions_round_trip() {
	for target in [1e-12, 0.01, 0.1, 0.5, 0.9, 0.99, 0.9999999999999998] {
		actual := erf(erf_inv(target))
		assert_close(actual, target, 3e-16)
	}
	for target in [5e-324, 1e-300, 1e-100, 1e-10, 0.1, 0.5, 1.5, 1.9, 2.0 - 1e-15] {
		actual := erfc(erfc_inv(target))
		tolerance := if target < 1e-200 { target * 2e-13 } else { math.max(target * 2e-14, 1e-16) }
		assert math.abs(actual - target) <= tolerance, 'erfc round trip ${target}: ${actual}'
	}
}

fn test_inverse_error_functions_domains_and_endpoints() {
	assert math.is_inf(erf_inv(-1.0), -1)
	assert math.is_inf(erf_inv(1.0), 1)
	assert math.is_inf(erfc_inv(0.0), 1)
	assert math.is_inf(erfc_inv(2.0), -1)
	assert erfc_inv(1.0) == 0.0
	assert math.is_nan(erf_inv(-1.0001))
	assert math.is_nan(erf_inv(1.0001))
	assert math.is_nan(erfc_inv(-1e-10))
	assert math.is_nan(erfc_inv(2.0001))
	assert math.is_nan(erf_inv(math.nan()))
	assert math.is_nan(erfc_inv(math.nan()))
	assert math.is_nan(erf_inv(math.inf(1)))
	assert math.is_nan(erfc_inv(math.inf(-1)))
}

fn test_scaled_complementary_error_function_reference_values() {
	assert_close(erfcx(0.0), 1.0, 1e-15)
	assert_close(erfcx(1.0), 0.427583576155807, 2e-15)
	assert_close(erfcx(-1.0), 5.008980080762283, 2e-14)
	assert_close(erfcx(5.0), 0.11070463773306863, 2e-15)
	assert_close(erfcx(10.0), 0.05614099274382259, 2e-15)
	assert_close(erfcx(100.0), 0.005641613782989433, 2e-16)
}

fn test_scaled_complementary_error_function_extremes() {
	assert erfcx(26.0) > erfcx(27.0)
	assert erfcx(27.0) > erfcx(100.0)
	assert erfcx(1e308) > 0.0
	assert_close(erfcx(1e308) / 1e-308, 0.5641895835477563, 1e-15)
	assert !math.is_inf(erfcx(-26.6), 0)
	assert math.is_inf(erfcx(-27.0), 1)
	assert erfcx(math.inf(1)) == 0.0
	assert math.is_inf(erfcx(math.inf(-1)), 1)
	assert math.is_nan(erfcx(math.nan()))
}
