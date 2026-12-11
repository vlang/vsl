module ml

import math

fn test_elasticnet_basic() {
	x_data := [[1.0], [2.0], [3.0], [4.0], [5.0]]
	y_data := [3.0, 5.0, 7.0, 9.0, 11.0]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!

	mut model := ElasticNet.new(mut data, 'elasticnet_test', 0.01, 0.5)
	model.train()

	pred := model.predict([3.0])
	assert math.abs(pred - 7.0) < 1.0
	assert model.is_fitted()
}

fn test_elasticnet_l1_ratio_extremes() {
	x_data := [[1.0], [2.0], [3.0], [4.0], [5.0]]
	y_data := [1.0, 2.0, 3.0, 4.0, 5.0]

	mut data1 := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut data2 := Data.from_raw_xy_sep[f64](x_data, y_data)!

	// l1_ratio = 1.0 should behave like Lasso
	mut en_lasso := ElasticNet.new(mut data1, 'en_lasso', 0.1, 1.0)
	en_lasso.train()

	// l1_ratio = 0.0 should behave like Ridge
	mut en_ridge := ElasticNet.new(mut data2, 'en_ridge', 0.1, 0.0)
	en_ridge.train()

	assert math.abs(en_lasso.predict([3.0]) - 3.0) < 1.0
	assert math.abs(en_ridge.predict([3.0]) - 3.0) < 1.0
}

fn test_elasticnet_matches_numpy_with_nonzero_feature_means() {
	x_data := [
		[101.0, 202.0, 50.1],
		[102.0, 200.5, 49.8],
		[103.0, 201.5, 50.3],
		[104.0, 203.0, 49.9],
		[105.0, 202.5, 50.0],
	]
	y_data := [10.0, 12.0, 15.0, 19.0, 21.0]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := ElasticNet.new_checked(mut data, 'en_numpy_offset', 0.5, 0.4)!
	model.max_iter = 5000
	model.tol = 1e-12
	model.train()

	expected_coef := [2.2923238696110118, 0.6109358569925886, 0.0]
	expected_intercept := -344.05730809673787
	for j in 0 .. expected_coef.len {
		assert math.abs(model.coef_[j] - expected_coef[j]) < 1e-9
	}
	assert math.abs(model.intercept_ - expected_intercept) < 1e-7
}

fn test_elasticnet_weighted_matches_numpy() {
	x_data := [
		[101.0, 202.0, 50.1],
		[102.0, 200.5, 49.8],
		[103.0, 201.5, 50.3],
		[104.0, 203.0, 49.9],
		[105.0, 202.5, 50.0],
	]
	y_data := [10.0, 12.0, 15.0, 19.0, 21.0]
	weights := [1.0, 2.0, 0.0, 1.5, 0.5]

	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := ElasticNet.new_checked(mut data, 'en_numpy_weighted', 0.5, 0.4)!
	model.max_iter = 5000
	model.tol = 1e-12
	model.train_with_sample_weights(weights)!

	expected_coef := [2.242237417330066, 0.7014908642527786, 0.0]
	expected_intercept := -357.20356462279585
	for j in 0 .. expected_coef.len {
		assert math.abs(model.coef_[j] - expected_coef[j]) < 1e-9
	}
	assert math.abs(model.intercept_ - expected_intercept) < 1e-7
}

fn test_elasticnet_l1_ratio_one_matches_lasso() {
	x_data := [[1.0, 0.5], [2.0, 1.5], [3.0, 1.0], [4.0, 2.5], [5.0, 2.0]]
	y_data := [3.5, 6.0, 7.5, 11.0, 12.0]

	mut d1 := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut d2 := Data.from_raw_xy_sep[f64](x_data, y_data)!

	mut en := ElasticNet.new_checked(mut d1, 'en_as_lasso', 0.2, 1.0)!
	en.max_iter = 5000
	en.tol = 1e-12
	en.train()

	mut lasso := Lasso.new(mut d2, 'lasso_ref', 0.2)
	lasso.max_iter = 5000
	lasso.tol = 1e-12
	lasso.train()

	for j in 0 .. en.coef_.len {
		assert math.abs(en.coef_[j] - lasso.coef_[j]) < 1e-10
	}
	assert math.abs(en.intercept_ - lasso.intercept_) < 1e-10
}

fn test_elasticnet_l1_ratio_zero_matches_ridge() {
	x_data := [[10.0, 2.0], [11.0, 0.5], [12.0, 1.5], [13.0, 3.0], [14.0, 2.5]]
	y_data := [10.0, 12.0, 15.0, 19.0, 21.0]
	alpha := 0.5

	mut d1 := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut d2 := Data.from_raw_xy_sep[f64](x_data, y_data)!

	mut en := ElasticNet.new_checked(mut d1, 'en_as_ridge', alpha, 0.0)!
	en.max_iter = 10000
	en.tol = 1e-13
	en.train()

	mut ridge := Ridge.new_checked(mut d2, 'ridge_ref', alpha * f64(x_data.len))!
	ridge.train()

	for j in 0 .. en.coef_.len {
		assert math.abs(en.coef_[j] - ridge.coef_[j]) < 1e-9
	}
	assert math.abs(en.intercept_ - ridge.intercept_) < 1e-8
}

fn test_elasticnet_sample_weights_match_duplicated_observations() {
	mut weighted_data := Data.from_raw_xy_sep[f64]([[0.0, 1.0], [1.0, 2.0], [2.0, 5.0]],
		[1.0, 3.0, 10.0])!
	mut duplicated_data := Data.from_raw_xy_sep[f64]([[0.0, 1.0], [1.0, 2.0], [1.0, 2.0]],
		[1.0, 3.0, 3.0])!

	mut weighted := ElasticNet.new_checked(mut weighted_data, 'en_weighted', 0.25, 0.5)!
	weighted.max_iter = 5000
	weighted.tol = 1e-12
	weighted.train_with_sample_weights([1.0, 2.0, 0.0])!

	mut duplicated := ElasticNet.new_checked(mut duplicated_data, 'en_duplicated', 0.25, 0.5)!
	duplicated.max_iter = 5000
	duplicated.tol = 1e-12
	duplicated.train()

	for j in 0 .. weighted.coef_.len {
		assert math.abs(weighted.coef_[j] - duplicated.coef_[j]) < 1e-10
	}
	assert math.abs(weighted.intercept_ - duplicated.intercept_) < 1e-10
}

fn test_elasticnet_handles_constant_feature() {
	x_data := [[5.0, 1.0], [5.0, 2.0], [5.0, 3.0], [5.0, 4.0]]
	y_data := [3.0, 5.0, 7.0, 9.0]
	mut data := Data.from_raw_xy_sep[f64](x_data, y_data)!
	mut model := ElasticNet.new_checked(mut data, 'en_const', 0.1, 0.5)!
	model.train()

	assert model.coef_[0] == 0.0
	assert model.coef_[1] > 1.0
}

fn test_elasticnet_failed_refit_preserves_state() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0], [3.0]], [2.0, 4.0, 6.0])!
	mut model := ElasticNet.new_checked(mut data, 'atomic_en', 0.1, 0.5)!
	model.train()
	prev_coef := model.coef_.clone()
	prev_intercept := model.intercept_

	model.train_with_sample_weights([0.0, 0.0, 0.0]) or {
		assert model.is_fitted()
		assert model.coef_ == prev_coef
		assert model.intercept_ == prev_intercept
		return
	}
	assert false, 'expected zero-sum sample weights to be rejected'
}

fn test_elasticnet_rejects_negative_alpha() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := ElasticNet.new_checked(mut data, 'bad_alpha', -0.1, 0.5) {
		assert false, 'expected negative alpha to be rejected'
	}
}

fn test_elasticnet_rejects_invalid_l1_ratio_low() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := ElasticNet.new_checked(mut data, 'bad_l1_low', 0.1, -0.01) {
		assert false, 'expected negative l1_ratio to be rejected'
	}
}

fn test_elasticnet_rejects_invalid_l1_ratio_high() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := ElasticNet.new_checked(mut data, 'bad_l1_high', 0.1, 1.01) {
		assert false, 'expected l1_ratio > 1 to be rejected'
	}
}

fn test_elasticnet_rejects_nan_l1_ratio() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	if _ := ElasticNet.new_checked(mut data, 'nan_l1', 0.1, math.nan()) {
		assert false, 'expected NaN l1_ratio to be rejected'
	}
}

fn test_elasticnet_rejects_empty_data() {
	mut data := Data.new[f64](0, 1, true, true)!
	if _ := ElasticNet.new_checked(mut data, 'empty_en', 0.1, 0.5) {
		assert false, 'expected empty data to be rejected'
	}
}

fn test_elasticnet_predict_checked_rejects_unfitted() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	model := ElasticNet.new_checked(mut data, 'unfitted_en', 0.1, 0.5)!
	if _ := model.predict_checked([1.0]) {
		assert false, 'expected unfitted prediction to fail'
	}
}

fn test_elasticnet_predict_checked_rejects_dimension_mismatch() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	mut model := ElasticNet.new_checked(mut data, 'dim_en', 0.1, 0.5)!
	model.train()
	if _ := model.predict_checked([1.0, 2.0]) {
		assert false, 'expected dimension mismatch to fail'
	}
}

fn test_elasticnet_predict_checked_rejects_non_finite_input() {
	mut data := Data.from_raw_xy_sep[f64]([[1.0], [2.0]], [1.0, 2.0])!
	mut model := ElasticNet.new_checked(mut data, 'nan_pred_en', 0.1, 0.5)!
	model.train()
	if _ := model.predict_checked([math.inf(1)]) {
		assert false, 'expected non-finite feature to fail'
	}
}
