module ml

fn extra_trees_data() ([][]f64, []f64) {
	mut data := [][]f64{}
	mut target := []f64{}
	for i in 0 .. 40 {
		x := f64(i) * 0.1 - 2.0
		data << [x]
		target << x * x + 0.5 * x
	}
	return data, target
}

fn test_extra_trees_fits_quadratic() {
	data, target := extra_trees_data()
	mut model := ExtraTreesRegressor.new(n_estimators: 40, max_depth: 6, seed: 3)!
	model.fit(data, target)!
	predictions := model.predict_many(data)!
	mut mean := 0.0
	for value in target {
		mean += value
	}
	mean /= f64(target.len)
	mut residual := 0.0
	mut total := 0.0
	for i in 0 .. target.len {
		delta := target[i] - predictions[i]
		residual += delta * delta
		deviation := target[i] - mean
		total += deviation * deviation
	}
	r2 := 1.0 - residual / total
	assert r2 > 0.9, 'R^2 was ${r2}'
}

fn test_extra_trees_is_deterministic() {
	data, target := extra_trees_data()
	mut first := ExtraTreesRegressor.new(n_estimators: 5, seed: 7)!
	mut second := ExtraTreesRegressor.new(n_estimators: 5, seed: 7)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
}

fn test_extra_trees_constant_target() {
	data := [[0.0], [1.0], [2.0], [3.0]]
	target := [f64(5.0), 5.0, 5.0, 5.0]
	mut model := ExtraTreesRegressor.new(n_estimators: 5, seed: 1)!
	model.fit(data, target)!
	assert model.predict([1.5])! == 5.0
}

fn test_extra_trees_rejects_mismatched_target() {
	mut model := ExtraTreesRegressor.new(n_estimators: 5)!
	model.fit([[1.0], [2.0]], [1.0]) or {
		assert err.msg().contains('target')
		return
	}
	assert false, 'mismatched target should be rejected'
}

fn test_extra_trees_rejects_prediction_before_fit() {
	model := ExtraTreesRegressor.new(n_estimators: 5)!
	model.predict([1.0]) or {
		assert err.msg().contains('fitted')
		return
	}
	assert false, 'prediction before fit should be rejected'
}

fn test_extra_trees_rejects_invalid_options() {
	if _ := ExtraTreesRegressor.new(n_estimators: 0) {
		assert false, 'zero estimators should be rejected'
	}
}

fn test_extra_trees_handles_opposite_sign_extreme_feature_bounds() {
	data := [[-1e308], [1e308]]
	target := [0.0, 10.0]
	mut model := ExtraTreesRegressor.new(n_estimators: 3, max_depth: 2, seed: 5)!
	model.fit(data, target)!
	assert model.predict([-1e308])! == 0.0
	assert model.predict([1e308])! == 10.0
}

fn test_extra_trees_predict_many_empty_requires_fitted_model() {
	mut model := ExtraTreesRegressor.new(n_estimators: 3)!
	model.predict_many([][]f64{}) or {
		assert err.msg().contains('fitted')
		model.fit([[0.0], [1.0]], [0.0, 1.0])!
		assert model.predict_many([][]f64{})!.len == 0
		return
	}
	assert false, 'predict_many on empty batch before fit should be rejected'
}
