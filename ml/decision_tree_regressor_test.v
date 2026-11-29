module ml

import math

fn test_regression_tree_splits_step_function() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 10.0, 10.0, 10.0]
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
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 10.0, 10.0, 10.0]
	mut first := DecisionTreeRegressor.new(3, 1, 0.0)!
	mut second := DecisionTreeRegressor.new(3, 1, 0.0)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
}

fn test_regression_tree_rejects_invalid_input() {
	DecisionTreeRegressor.new(-1, 1, 0.0) or {
		return
	}
	assert false, 'expected a negative depth to be rejected'
	mut model := DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([], []) or {
		return
	}
	assert false, 'expected an empty matrix to be rejected'
	model = DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0), 2.0]], [f64(1.0)]) or {
		return
	}
	assert false, 'expected ragged rows to be rejected'
	model.predict([f64(1.0)]) or {
		return
	}
	assert false, 'expected predict before fit to be rejected'
	model = DecisionTreeRegressor.new(2, 1, 0.0)!
	model.fit([[f64(1.0)]], [f64(1.0)])!
	model.predict([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected a wrong feature count to be rejected'
}
