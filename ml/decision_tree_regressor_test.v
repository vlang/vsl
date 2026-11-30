module ml

import math

fn regression_step_data() ([][]f64, []f64) {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 10.0, 10.0, 10.0]
	return data, target
}

fn test_regression_tree_splits_step_function() {
	data, target := regression_step_data()
	mut model := DecisionTreeRegressor.new(4, 1, 0.0) or {
		assert false, 'construction failed'
		return
	}
	model.fit(data, target) or {
		assert false, 'fit failed: ${err}'
		return
	}
	predictions := model.predict_many(data) or {
		assert false, 'predict failed: ${err}'
		return
	}
	for i, expected in target {
		assert math.abs(predictions[i] - expected) < 1e-12
	}
	assert math.abs(model.predict([2.5])! - 0.0) < 1e-12
	assert math.abs(model.predict([4.0])! - 10.0) < 1e-12
}

fn test_regression_tree_approximates_linear_data() {
	mut data := [][]f64{len: 12, init: []f64{len: 1}}
	mut target := []f64{len: 12}
	for i in 0 .. 12 {
		data[i][0] = f64(i)
		target[i] = 2.0 * f64(i)
	}
	mut model := DecisionTreeRegressor.new(10, 1, 0.0)!
	model.fit(data, target)!
	predictions := model.predict_many(data)!
	for i, expected in target {
		assert math.abs(predictions[i] - expected) < 1e-12
	}
}

fn test_regression_tree_constant_target() {
	data := [[f64(1.0)], [2.0], [3.0]]
	target := [f64(5.0), 5.0, 5.0]
	mut model := DecisionTreeRegressor.new(4, 1, 0.0)!
	model.fit(data, target)!
	for row in data {
		assert math.abs(model.predict(row)! - 5.0) < 1e-12
	}
}

fn test_regression_tree_depth_zero_is_mean() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0]]
	target := [f64(0.0), 2.0, 4.0, 6.0]
	mut model := DecisionTreeRegressor.new(0, 1, 0.0)!
	model.fit(data, target)!
	assert math.abs(model.predict([f64(100.0)])! - 3.0) < 1e-12
}

fn test_regression_tree_is_deterministic() {
	data, target := regression_step_data()
	mut first := DecisionTreeRegressor.new(3, 1, 0.0)!
	mut second := DecisionTreeRegressor.new(3, 1, 0.0)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
}

fn test_regression_tree_midpoint_does_not_overflow() {
	// (1e308 + 1.1e308) overflows to +Inf; halving before adding must not.
	data := [[f64(1e308)], [f64(1.1e308)]]
	target := [f64(0.0), 10.0]
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit(data, target)!
	assert math.abs(model.predict([f64(1e308)])! - 0.0) < 1e-12
	assert math.abs(model.predict([f64(1.1e308)])! - 10.0) < 1e-12
}

fn test_regression_tree_respects_min_samples_leaf() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0]]
	target := [f64(0.0), 0.0, 0.0, 10.0]
	mut model := DecisionTreeRegressor.new(4, 3, 0.0)!
	model.fit(data, target)!
	for row in data {
		assert math.abs(model.predict(row)! - 2.5) < 1e-12
	}
}

fn test_regression_tree_respects_min_split_gain() {
	data, target := regression_step_data()
	mut model := DecisionTreeRegressor.new(4, 1, 26.0)!
	model.fit(data, target)!
	for row in data {
		assert math.abs(model.predict(row)! - 5.0) < 1e-12
	}
}

fn test_regression_tree_rejects_negative_depth() {
	DecisionTreeRegressor.new(-1, 1, 0.0) or {
		assert err.msg().contains('non-negative')
		return
	}
	assert false, 'expected a negative depth to be rejected'
}

fn test_regression_tree_rejects_zero_min_samples_leaf() {
	DecisionTreeRegressor.new(2, 0, 0.0) or {
		assert err.msg().contains('non-negative')
		return
	}
	assert false, 'expected min_samples_leaf=0 to be rejected'
}

fn test_regression_tree_rejects_negative_min_split_gain() {
	DecisionTreeRegressor.new(2, 1, -1.0) or {
		assert err.msg().contains('min_split_gain')
		return
	}
	assert false, 'expected a negative min_split_gain to be rejected'
}

fn test_regression_tree_rejects_non_finite_min_split_gain() {
	DecisionTreeRegressor.new(2, 1, math.nan()) or {
		assert err.msg().contains('min_split_gain')
		return
	}
	assert false, 'expected a NaN min_split_gain to be rejected'
}

fn test_regression_tree_rejects_empty_matrix() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([], []) or {
		assert err.msg().contains('non-empty')
		return
	}
	assert false, 'expected an empty matrix to be rejected'
}

fn test_regression_tree_rejects_ragged_rows() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0), 2.0], [f64(3.0)]], [f64(1.0), 2.0]) or {
		assert err.msg().contains('equal length')
		return
	}
	assert false, 'expected ragged rows to be rejected'
}

fn test_regression_tree_rejects_non_finite_features() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0), math.inf(1)], [f64(3.0), 4.0]], [f64(1.0), 2.0]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'expected non-finite features to be rejected'
}

fn test_regression_tree_rejects_non_finite_target() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0)], [f64(3.0)]], [f64(1.0), math.nan()]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'expected a non-finite target to be rejected'
}

fn test_regression_tree_rejects_predict_before_fit() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.predict([f64(1.0)]) or {
		assert err.msg().contains('fitted')
		return
	}
	assert false, 'expected predict before fit to be rejected'
}

fn test_regression_tree_rejects_empty_predict_many_before_fit() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.predict_many([][]f64{}) or {
		assert err.msg().contains('fitted')
		return
	}
	assert false, 'expected predict_many before fit to reject an empty batch'
}

fn test_regression_tree_rejects_wrong_feature_count() {
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0)]], [f64(1.0)])!
	model.predict([f64(1.0), 2.0]) or {
		assert err.msg().contains('expected 1 features')
		return
	}
	assert false, 'expected a wrong feature count to be rejected'
}

fn test_regression_tree_rejects_non_finite_prediction() {
	data := [[f64(1.0)], [f64(3.0)]]
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit(data, [f64(1.0), 2.0])!
	model.predict([math.inf(1)]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'expected non-finite prediction features to be rejected'
}
