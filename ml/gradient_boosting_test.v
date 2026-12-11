module ml

import math

fn boosting_test_data() ([][]f64, []f64) {
	mut data := [][]f64{}
	mut target := []f64{}
	for i in 0 .. 40 {
		x := f64(i) * 0.1 - 2.0
		data << [x]
		target << x * x + 0.5 * x
	}
	return data, target
}

fn test_gradient_boosting_fits_quadratic() {
	data, target := boosting_test_data()
	mut model := GradientBoostingRegressor.new(
		n_estimators:  60
		learning_rate: 0.2
		max_depth:     3
	)!
	model.fit(data, target)!
	r2 := model.score(data, target)!
	assert r2 > 0.95, 'R^2 was ${r2}'
	prediction := model.predict([0.5])!
	expected := 0.25 + 0.25
	assert math.abs(prediction - expected) < 0.2, 'prediction ${prediction}'
}

fn test_gradient_boosting_is_deterministic() {
	data, target := boosting_test_data()
	mut first := GradientBoostingRegressor.new(n_estimators: 5, max_depth: 3)!
	mut second := GradientBoostingRegressor.new(n_estimators: 5, max_depth: 3)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
}

fn test_gradient_boosting_rejects_mismatched_target() {
	mut model := GradientBoostingRegressor.new(n_estimators: 5)!
	model.fit([[1.0], [2.0]], [1.0]) or {
		assert err.msg().contains('target length')
		return
	}
	assert false, 'mismatched target should be rejected'
}

fn test_gradient_boosting_rejects_invalid_learning_rate() {
	if _ := GradientBoostingRegressor.new(n_estimators: 5, learning_rate: 0.0) {
		assert false, 'zero learning rate should be rejected'
	}
}

fn test_gradient_boosting_rejects_prediction_before_fit() {
	model := GradientBoostingRegressor.new(n_estimators: 5)!
	model.predict([1.0]) or {
		assert err.msg().contains('not fitted')
		return
	}
	assert false, 'prediction before fit should be rejected'
}
