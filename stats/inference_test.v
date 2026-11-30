module stats

import math

const inference_a = [f64(2.0), 4.0, 6.0, 8.0, 10.0]
const inference_b = [f64(3.0), 5.0, 7.0, 9.0, 11.0]

fn test_mean_confidence_interval_matches_t_critical() {
	interval := mean_confidence_interval(inference_a, 0.95)!
	assert math.abs(interval.estimate - 6.0) < 1e-12
	assert math.abs(interval.df - 4.0) < 1e-12
	assert math.abs(interval.lower - 2.0735177) < 1e-4
	assert math.abs(interval.upper - 9.9264823) < 1e-4
	assert interval.lower < interval.estimate && interval.estimate < interval.upper
}

fn test_t_test_one_sample_matches_reference() {
	result := t_test_one_sample(inference_a, 5.0, .two_sided)!
	assert math.abs(result.statistic - 0.7071067811865475) < 1e-10
	assert math.abs(result.df - 4.0) < 1e-12
	assert math.abs(result.difference - 1.0) < 1e-12
	// t = 1/sqrt(2) with df = 4 has the exact two-sided p-value 14/27.
	assert math.abs(result.p_value - 14.0 / 27.0) < 1e-12
}

fn test_t_test_one_sample_sidedness() {
	greater := t_test_one_sample(inference_a, 5.0, .greater)!
	less := t_test_one_sample(inference_a, 5.0, .less)!
	two_sided := t_test_one_sample(inference_a, 5.0, .two_sided)!
	assert math.abs(greater.p_value - two_sided.p_value / 2.0) < 1e-12
	assert math.abs(less.p_value - (1.0 - two_sided.p_value / 2.0)) < 1e-12
	assert less.p_value > 0.7
}

fn test_t_test_paired_matches_reference() {
	before := [f64(1.0), 2.0, 3.0, 4.0, 5.0]
	after := [f64(2.0), 4.0, 5.0, 8.0, 10.0]
	result := t_test_paired(before, after, .two_sided)!
	assert math.abs(result.statistic - 3.810317377662721) < 1e-10
	assert math.abs(result.df - 4.0) < 1e-12
	assert math.abs(result.difference - 2.8) < 1e-12
	assert math.abs(result.p_value - 0.01893999467345647) < 1e-4
}

fn test_t_test_independent_welch_matches_reference() {
	result := t_test_independent([f64(1.0), 2.0, 3.0, 4.0, 5.0], inference_b, false, .two_sided)!
	assert math.abs(result.statistic + 2.5298221281347035) < 1e-10
	assert math.abs(result.df - 5.882352941176471) < 1e-9
	assert math.abs(result.p_value - 0.04546461860237682) < 1e-6
}

fn test_t_test_independent_pooled_matches_reference() {
	result := t_test_independent([f64(1.0), 2.0, 3.0, 4.0, 5.0], inference_b, true, .two_sided)!
	assert math.abs(result.statistic + 2.5298221281347035) < 1e-10
	assert math.abs(result.df - 8.0) < 1e-12
	assert math.abs(result.p_value - 0.03526520347442166) < 1e-4
}

fn test_chi_square_goodness_of_fit_matches_reference() {
	result := chi_square_goodness_of_fit([10.0, 20.0, 30.0], [20.0, 20.0, 20.0])!
	assert math.abs(result.statistic - 10.0) < 1e-12
	assert math.abs(result.df - 2.0) < 1e-12
	assert math.abs(result.p_value - 0.006737946999085467) < 1e-12
}

fn test_chi_square_independence_matches_reference() {
	table := [[f64(10.0), 20.0], [20.0, 10.0]]
	result := chi_square_independence(table)!
	assert math.abs(result.statistic - 6.666666666666667) < 1e-10
	assert math.abs(result.df - 1.0) < 1e-12
	assert math.abs(result.p_value - 0.009823274507519242) < 1e-10
}

fn test_chi_square_independence_handles_huge_uniform_table() {
	result := chi_square_independence([[f64(1e200), 1e200], [1e200, 1e200]])!
	assert result.statistic == 0.0
	assert result.p_value == 1.0
}

fn test_chi_square_independence_scales_with_total_count() {
	small := chi_square_independence([[f64(10.0), 20.0], [20.0, 10.0]])!
	huge := chi_square_independence([[f64(1e200), 2e200], [2e200, 1e200]])!
	// Totals are 60 and 6e200: the statistic must grow with the total count
	// instead of overflowing.
	assert math.abs(huge.statistic / small.statistic - 1e199) / 1e199 < 1e-12
}

fn test_adjust_p_values_methods() {
	pvalues := [f64(0.01), 0.02, 0.03, 0.04, 0.05]
	bonferroni := adjust_p_values(pvalues, .bonferroni)!
	assert bonferroni == [f64(0.05), 0.1, 0.15, 0.2, 0.25]
	bh := adjust_p_values(pvalues, .benjamini_hochberg)!
	assert bh == [f64(0.05), 0.05, 0.05, 0.05, 0.05]
	assert pvalues == [f64(0.01), 0.02, 0.03, 0.04, 0.05]
}

fn test_adjust_p_values_bh_preserves_order_with_unsorted_input() {
	adjusted := adjust_p_values([f64(0.03), 0.01, 0.05], .benjamini_hochberg)!
	assert math.abs(adjusted[0] - 0.045) < 1e-12
	assert math.abs(adjusted[1] - 0.03) < 1e-12
	assert math.abs(adjusted[2] - 0.05) < 1e-12
}

fn test_t_tail_of_huge_statistic_is_representable() {
	result := t_test_one_sample([f64(0.0), 2.0], 1e200, .two_sided)!
	expected := 2.0 / (math.pi * 1e200)
	assert math.abs(result.p_value / expected - 1.0) < 1e-9
}

fn test_extreme_confidence_brackets_the_critical_value() {
	confidence := 0.99999999999999
	interval := mean_confidence_interval([f64(0.0), 2.0], confidence)!
	alpha := 0.5 * (1.0 - confidence)
	expected := 1.0 / (math.pi * alpha)
	assert math.abs(interval.upper / expected - 1.0) < 1e-4
}

fn test_pooled_variance_does_not_overflow() {
	huge := [f64(-8e153), 8e153]
	result := t_test_independent(huge, huge, true, .two_sided)!
	assert result.statistic == 0.0
	assert result.p_value == 1.0
}

fn test_welch_df_is_scale_invariant() {
	base := t_test_independent([f64(1.0), 2.0, 3.0], [f64(2.0), 3.0, 4.0], false, .two_sided)!
	mut scaled_a := []f64{len: 3}
	mut scaled_b := []f64{len: 3}
	for i, value in [f64(1.0), 2.0, 3.0] {
		scaled_a[i] = value * 1e100
		scaled_b[i] = (value + 1.0) * 1e100
	}
	scaled := t_test_independent(scaled_a, scaled_b, false, .two_sided)!
	assert math.abs(scaled.df - base.df) < 1e-9
	assert math.abs(scaled.statistic - base.statistic) < 1e-9
}

fn test_chi_square_goodness_of_fit_rejects_unequal_totals() {
	chi_square_goodness_of_fit([f64(20.0), 20.0], [f64(10.0), 10.0]) or {
		assert err.msg().contains('totals must agree')
		return
	}
	assert false, 'unequal observed and expected totals should be rejected'
}

fn test_gamma_series_rejects_unconverged_result() {
	gamma_series(500000.0, 500000.0) or {
		assert err.msg().contains('did not converge')
		return
	}
	assert false, 'an unconverged gamma series should be rejected'
}

fn test_inference_rejects_single_observation() {
	if _ := mean_confidence_interval([1.0], 0.95) {
		assert false, 'expected a single observation to be rejected'
	}
}

fn test_inference_rejects_short_independent_sample() {
	if _ := t_test_independent(inference_a, [2.0], false, .two_sided) {
		assert false, 'expected a short independent sample to be rejected'
	}
}

fn test_inference_rejects_confidence_of_one() {
	if _ := mean_confidence_interval(inference_a, 1.0) {
		assert false, 'expected confidence of one to be rejected'
	}
}

fn test_inference_rejects_mismatched_paired_lengths() {
	if _ := t_test_paired([f64(1.0), 2.0], [1.0], .two_sided) {
		assert false, 'expected mismatched paired lengths to be rejected'
	}
}

fn test_chi_square_rejects_zero_expected_count() {
	if _ := chi_square_goodness_of_fit([10.0, 20.0], [20.0, 0.0]) {
		assert false, 'expected a zero expected count to be rejected'
	}
}

fn test_chi_square_rejects_ragged_table() {
	if _ := chi_square_independence([[1.0, 2.0], [3.0]]) {
		assert false, 'expected a ragged table to be rejected'
	}
}

fn test_adjust_p_values_rejects_out_of_range() {
	if _ := adjust_p_values([f64(1.5)], .bonferroni) {
		assert false, 'expected out-of-range p-values to be rejected'
	}
}

fn test_mean_confidence_interval_tiny_confidence() {
	// confidence = 1e-20 must not round away: 0.5 * (1.0 - confidence) is
	// exactly 0.5 in f64, which would collapse the interval to a point.
	interval := mean_confidence_interval([f64(-1.0), 1.0], 1e-20)!
	half := (interval.upper - interval.lower) * 0.5
	assert math.abs(half - 1.5707963267948966e-20) < 1e-21
}

fn test_t_test_one_sample_overflow_statistic_has_representable_p() {
	// The difference overflows the t statistic, but the two-sided p-value
	// is about 3.18e-309 and fits comfortably in f64.
	result := t_test_one_sample([f64(0.0), 0.5], 1e308, .two_sided)!
	assert result.p_value > 0.0
	assert result.p_value < 1e-300
}

fn test_t_test_near_zero_statistic_keeps_central_probability() {
	// df = 1 and |t| = 1e-9: df / (df + t*t) rounds to 1.0, which would
	// report p_value = 1 instead of approximately 0.99999999936338.
	result := t_test_one_sample([f64(-1.0), 1.0], 1e-9, .two_sided)!
	assert math.abs(result.p_value - 0.99999999936338) < 1e-10
}

fn test_chi_square_goodness_of_fit_rejects_relative_total_mismatch() {
	chi_square_goodness_of_fit([f64(1e-20), 0.0], [f64(1e-30), 1e-30]) or {
		assert err.msg().contains('totals must agree')
		return
	}
	assert false, 'a relative total mismatch should be rejected'
}

fn test_chi_square_goodness_of_fit_accepts_equal_tiny_totals() {
	result := chi_square_goodness_of_fit([f64(1e-20), 1e-20], [f64(1e-20), 1e-20])!
	assert result.statistic == 0.0
	assert result.p_value == 1.0
}

fn test_chi_square_independence_preserves_tiny_expected_count() {
	// The bottom-right expected count is about 1e-230: dividing the smaller
	// margin by the total first rounds it to zero and wrongly rejects the
	// table.
	result := chi_square_independence([[f64(1e300), 1e100], [1e-30, 0.0]])!
	assert math.abs(result.statistic / 1e-230 - 1.0) < 1e-9
	assert result.p_value == 1.0
}

fn test_chi_square_large_shape_near_mean_returns_p_value() {
	// statistic == df == 20000: the gamma series cannot converge here, but
	// the continued fraction can, so a valid input must produce a p-value
	// near one half instead of an error.
	mut observed := []f64{len: 20001}
	mut expected := []f64{len: 20001}
	for i in 0 .. 10000 {
		observed[2 * i] = 90.0
		observed[2 * i + 1] = 110.0
		expected[2 * i] = 100.0
		expected[2 * i + 1] = 100.0
	}
	observed[20000] = 100.0
	expected[20000] = 100.0
	result := chi_square_goodness_of_fit(observed, expected)!
	assert result.statistic == 20000.0
	assert result.df == 20000.0
	assert result.p_value > 0.49
	assert result.p_value < 0.51
}

fn test_gamma_upper_tail_large_shape_near_boundary() {
	// a = 5e6, x = a + 1: the continued fraction needs about 1538
	// iterations, so a 500-iteration cap would return an unconverged value.
	q := gamma_upper_regularized(5000000.0, 5000001.0)!
	assert q > 0.499
	assert q < 0.5
}

fn test_summarize_is_order_independent_for_large_magnitudes() {
	forward := summarize([f64(10000000000000002.0), 10000000000000000.0], 1)!
	backward := summarize([f64(10000000000000000.0), 10000000000000002.0], 1)!
	assert forward.variance == 2.0
	assert backward.variance == 2.0
	assert math.abs(forward.mean - 10000000000000000.0) <= 2.0
	constant := summarize([f64(5.0), 5.0], 1)!
	assert constant.variance == 0.0
}

fn test_inference_rejects_non_finite_sample() {
	if _ := t_test_one_sample([f64(1.0), math.nan(), 3.0], 0.0, .two_sided) {
		assert false, 'expected non-finite samples to be rejected'
	}
}

fn inference_is_rejected(f fn () !bool) bool {
	f() or { return true }
	return false
}

fn test_inference_rejects_every_invalid_parameter() {
	// Each case is asserted independently: a single `or { return }` would
	// skip every case after the first rejection.
	assert inference_is_rejected(fn () !bool {
		return mean_confidence_interval([f64(2.0), 4.0], 0.0)!.estimate == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return mean_confidence_interval([f64(2.0), 4.0], 1.5)!.estimate == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return mean_confidence_interval([f64(2.0), 4.0], math.nan())!.estimate == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return t_test_one_sample([f64(1.0), 2.0], math.inf(1), .two_sided)!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return t_test_paired([f64(1.0), math.nan()], [f64(2.0), 3.0], .two_sided)!.p_value == 0.0
	})
	// A valid parameter set must succeed so the helper cannot reject everything.
	valid := t_test_one_sample([f64(1.0), 2.0], 0.0, .two_sided) or {
		assert false, 'valid parameters were rejected: ${err}'
		return
	}
	assert valid.df == 1.0
	assert inference_is_rejected(fn () !bool {
		return chi_square_goodness_of_fit([f64(1.0), 2.0], [f64(1.0)])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_goodness_of_fit([f64(5.0)], [f64(5.0)])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_goodness_of_fit([f64(-1.0), 2.0], [f64(1.0), 1.0])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_goodness_of_fit([f64(0.0), 0.0], [f64(1.0), 1.0])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_independence([[f64(1.0), 2.0]])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_independence([[f64(-1.0), 2.0], [3.0, 4.0]])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return chi_square_independence([[f64(0.0), 0.0], [0.0, 0.0]])!.p_value == 0.0
	})
	assert inference_is_rejected(fn () !bool {
		return adjust_p_values([]f64{}, .bonferroni)!.len == 0
	})
	assert inference_is_rejected(fn () !bool {
		return adjust_p_values([f64(math.nan())], .bonferroni)!.len == 0
	})
}
