module ml

import math

fn test_ridge_basic() {
	x_data := [[1.0], [2.0], [3.0], [4.0], [5.0]]
	y_data := [3.0, 5.0, 7.0, 9.0, 11.0]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!

	mut model := Ridge.new(mut data, 'ridge_test', 0.1)
	model.train()

	pred := model.predict([3.0])
	assert math.abs(pred - 7.0) < 0.5
	assert model.is_fitted()
}

fn test_ridge_weighted_fit_ignores_zero_weight_samples() {
	mut data := Data.from_raw_xy_sep[f64]([[0.0], [1.0], [2.0]], [1.0, 2.0, 4.0])!
	mut model := Ridge.new(mut data, 'ridge_weighted', 0.25)

	model.train_with_sample_weights([1.0, 3.0, 0.0])!

	assert math.abs(model.coef_[0] - 0.75) < 1e-12
	assert math.abs(model.intercept_ - 1.1875) < 1e-12
	assert math.abs(model.predict([2.0]) - 2.6875) < 1e-12
}

fn test_ridge_matches_numpy_closed_form_weighted_with_constant_feature() {
	x_data := [
		[10.0, 20.0, 5.0],
		[11.0, 22.0, 5.0],
		[12.0, 21.0, 5.0],
		[13.0, 25.0, 5.0],
		[14.0, 24.0, 5.0],
	]
	y_data := [31.0, 35.0, 36.0, 42.0, 43.0]
	weights := [1.0, 2.0, 0.5, 1.5, 0.0]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := Ridge.new_checked(mut data, 'ridge_numpy_weighted', 0.5)!
	model.train_with_sample_weights(weights)!

	expected_coef := [1.556886227544909, 1.2095808383233542, 0.0]
	expected_intercept := -8.598802395209589
	for j in 0 .. expected_coef.len {
		assert math.abs(model.coef_[j] - expected_coef[j]) < 1e-11
	}
	assert math.abs(model.intercept_ - expected_intercept) < 1e-11
	pred := model.predict_checked([12.5, 23.0, 5.0])!
	assert math.abs(pred - 38.68263473053892) < 1e-11
}

fn test_ridge_underdetermined_matches_numpy_closed_form() {
	x_data := [
		[1.0, 2.0, -1.0, 0.5, 3.0],
		[2.0, 0.0, 1.0, 1.5, -1.0],
		[0.0, 1.0, 2.0, -0.5, 1.0],
	]
	y_data := [4.0, 2.5, 1.0]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := Ridge.new_checked(mut data, 'ridge_underdetermined', 1.5)!
	model.train()

	expected_coef := [
		0.2630732099758649,
		0.08930008045052291,
		-0.499597747385358,
		0.2630732099758648,
		0.17860016090104594,
	]
	expected_intercept := 2.1705551086082058
	for j in 0 .. expected_coef.len {
		assert math.abs(model.coef_[j] - expected_coef[j]) < 1e-12
	}
	assert math.abs(model.intercept_ - expected_intercept) < 1e-12
	pred := model.predict_checked([1.0, 1.0, 1.0, 1.0, 1.0])!
	assert math.abs(pred - 2.4650040225261463) < 1e-12
}

fn test_ridge_sample_weights_match_duplicated_observations() {
	mut weighted_data := Data.from_raw_xy_sep[f64]([[0.0, 1.0], [1.0, 2.0], [2.0, 5.0]],
		[1.0, 3.0, 10.0])!
	mut duplicated_data := Data.from_raw_xy_sep[f64]([[0.0, 1.0], [1.0, 2.0], [1.0, 2.0]],
		[1.0, 3.0, 3.0])!

	mut weighted := Ridge.new(mut weighted_data, 'weighted_ridge', 0.5)
	mut duplicated := Ridge.new(mut duplicated_data, 'duplicated_ridge', 0.5)
	weighted.train_with_sample_weights([1.0, 2.0, 0.0])!
	duplicated.train()

	for j in 0 .. weighted.coef_.len {
		assert math.abs(weighted.coef_[j] - duplicated.coef_[j]) < 1e-12
	}
	assert math.abs(weighted.intercept_ - duplicated.intercept_) < 1e-12
}

fn test_ridge_high_regularization_shrinks_coefficients() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0], [3.0], [4.0]], [3.0, 5.0, 7.0, 9.0])!
	mut low_reg := Ridge.new(mut data, 'low_reg', 0.01)
	low_reg.train()

	mut data2 := Data.from_raw_xy_sep[f64]([[1.0], [2.0], [3.0], [4.0]], [3.0, 5.0, 7.0, 9.0])!
	mut high_reg := Ridge.new(mut data2, 'high_reg', 1000.0)
	high_reg.train()

	assert math.abs(high_reg.coef_[0]) < math.abs(low_reg.coef_[0])
	assert math.abs(high_reg.predict([2.5]) - 6.0) < 0.01
}

fn test_ridge_failed_refit_preserves_state() {
	mut data := Data.from_raw_xy_sep[f64]([[0.0], [1.0], [2.0]], [1.0, 2.0, 4.0])!
	mut model := Ridge.new(mut data, 'atomic_ridge', 0.25)
	model.train()
	prev_coef := model.coef_.clone()
	prev_intercept := model.intercept_

	model.train_with_sample_weights([-1.0, 1.0, 1.0]) or {
		assert model.is_fitted()
		assert model.coef_ == prev_coef
		assert model.intercept_ == prev_intercept
		return
	}
	assert false, 'expected negative sample weights to be rejected'
}

fn test_ridge_new_checked_rejects_negative_alpha() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := Ridge.new_checked(mut data, 'bad_alpha', -0.1) {
		assert false, 'expected negative alpha to be rejected'
	}
}

fn test_ridge_new_checked_rejects_nan_alpha() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := Ridge.new_checked(mut data, 'nan_alpha', math.nan()) {
		assert false, 'expected NaN alpha to be rejected'
	}
}

fn test_ridge_new_checked_rejects_empty_data() {
	mut data := Data.new[f64](0, 1, true, true)!
	if _ := Ridge.new_checked(mut data, 'empty_data', 1.0) {
		assert false, 'expected empty data to be rejected'
	}
}

fn test_ridge_predict_checked_rejects_unfitted() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	model := Ridge.new_checked(mut data, 'unfitted', 1.0)!
	if _ := model.predict_checked([1.0]) {
		assert false, 'expected unfitted prediction to fail'
	}
}

fn test_ridge_predict_checked_rejects_dimension_mismatch() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	mut model := Ridge.new_checked(mut data, 'dim_mismatch', 1.0)!
	model.train()
	if _ := model.predict_checked([1.0, 2.0]) {
		assert false, 'expected dimension mismatch to fail'
	}
}

fn test_ridge_predict_checked_rejects_non_finite_input() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	mut model := Ridge.new_checked(mut data, 'nan_pred', 1.0)!
	model.train()
	if _ := model.predict_checked([math.nan()]) {
		assert false, 'expected NaN feature to fail'
	}
}

fn test_ridge_alpha_zero_singular_zero_variance_does_not_corrupt() ! {
	x_data := [[1.0, 5.0], [2.0, 5.0], [3.0, 5.0], [4.0, 5.0]]
	y_data := [2.0, 4.0, 6.0, 8.0]
	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := Ridge.new_checked(mut data, 'ridge_alpha0_zv', 0.0)!
	// Either reject singular normal matrix at alpha == 0.0 OR produce accurate fit;
	// must never silently fit corrupted coefficients (coef_ = [10, 0], intercept_ = -20).
	model.train_with_sample_weights([]f64{}) or { return }
	for i in 0 .. x_data.len {
		pred := model.predict_checked(x_data[i])!
		assert math.abs(pred - y_data[i]) < 1e-6, 'corrupted prediction ${pred} != ${y_data[i]} (coef_=${model.coef_}, intercept_=${model.intercept_})'
	}
}

fn test_ridge_alpha_zero_singular_collinear_does_not_corrupt() ! {
	x_data := [[1.0, 2.0], [2.0, 4.0], [3.0, 6.0], [4.0, 8.0]]
	y_data := [2.0, 4.0, 6.0, 8.0]
	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := Ridge.new_checked(mut data, 'ridge_alpha0_col', 0.0)!
	model.train_with_sample_weights([]f64{}) or { return }
	for i in 0 .. x_data.len {
		pred := model.predict_checked(x_data[i])!
		assert math.abs(pred - y_data[i]) < 1e-6, 'corrupted prediction ${pred} != ${y_data[i]} (coef_=${model.coef_}, intercept_=${model.intercept_})'
	}
}

fn test_ridge_alpha_zero_underdetermined_min_norm() ! {
	x_data := [[1.0, 2.0, 3.0], [4.0, 5.0, 6.0]]
	y_data := [1.0, 2.0]
	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := Ridge.new_checked(mut data, 'ridge_alpha0_underdetermined', 0.0)!
	model.train_with_sample_weights([]f64{})!
	for j in 0 .. 3 {
		assert math.abs(model.coef_[j] - 1.0 / 9.0) < 1e-12
	}
	assert math.abs(model.intercept_ - 1.0 / 3.0) < 1e-12
	for i in 0 .. x_data.len {
		pred := model.predict_checked(x_data[i])!
		assert math.abs(pred - y_data[i]) < 1e-12
	}
}
