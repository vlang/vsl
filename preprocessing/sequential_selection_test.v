module preprocessing

import math

fn subset_correlation(data [][]f64, target []f64, features []int) !f64 {
	if features.len == 0 {
		return error('empty subset')
	}
	mut projected := []f64{len: data.len}
	for i, row in data {
		mut total := 0.0
		for feature in features {
			total += row[feature]
		}
		projected[i] = total
	}
	mut mean_x := 0.0
	mut mean_y := 0.0
	for i in 0 .. data.len {
		mean_x += projected[i]
		mean_y += target[i]
	}
	mean_x /= f64(data.len)
	mean_y /= f64(data.len)
	mut covariance := 0.0
	mut variance_x := 0.0
	mut variance_y := 0.0
	for i in 0 .. data.len {
		dx := projected[i] - mean_x
		dy := target[i] - mean_y
		covariance += dx * dy
		variance_x += dx * dx
		variance_y += dy * dy
	}
	if variance_x == 0.0 || variance_y == 0.0 {
		return 0.0
	}
	return math.abs(covariance / math.sqrt(variance_x * variance_y))
}

fn nan_scorer(_ [][]f64, _ []f64, _ []int) !f64 {
	return math.nan()
}

fn selection_data() ([][]f64, []f64) {
	mut data := [][]f64{len: 40, init: []f64{len: 4}}
	mut target := []f64{len: 40}
	for i in 0 .. 40 {
		x0 := f64(i % 7) - 3.0
		x1 := f64((i * 3) % 5) - 2.0
		x2 := f64((i * 5) % 3) - 1.0
		x3 := f64((i * 7) % 11) - 5.0
		data[i] = [x0, x1, x2, x3]
		target[i] = 2.0 * x0 + x1 + 0.05 * x2
	}
	return data, target
}

fn test_sequential_forward_selection_picks_predictive_features() {
	data, target := selection_data()
	mut selector := SequentialForwardSelector.new(2, subset_correlation)
	transformed := selector.fit_transform(data, target) or {
		assert false, 'SFS fit failed: ${err}'
		return
	}
	assert selector.get_support()! == [0, 1]
	assert selector.scores_.len == 2
	assert selector.scores_[1] >= selector.scores_[0]
	assert transformed.len == 40
	assert transformed[0].len == 2
	assert transformed[0][0] == data[0][0]
	assert transformed[0][1] == data[0][1]
	assert selector.get_feature_names_out(['a', 'b', 'c', 'd'])! == ['a', 'b']
}

fn test_rfe_removes_weak_features() {
	data, target := selection_data()
	mut selector := RFE.new(2, 1, subset_correlation)
	selector.fit(data, target) or {
		assert false, 'RFE fit failed: ${err}'
		return
	}
	assert selector.get_support()! == [0, 1]
	assert selector.scores_.len == 3
	transformed := selector.transform(data) or {
		assert false, 'RFE transform failed: ${err}'
		return
	}
	assert transformed[0].len == 2
	assert transformed[0][0] == data[0][0]
	assert selector.get_feature_names_out(['a', 'b', 'c', 'd'])! == ['a', 'b']
}

fn test_sequential_selectors_are_deterministic() {
	data, target := selection_data()
	mut first := SequentialForwardSelector.new(3, subset_correlation)
	mut second := SequentialForwardSelector.new(3, subset_correlation)
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.get_support()! == second.get_support()!
	assert first.scores_ == second.scores_

	mut first_rfe := RFE.new(3, 1, subset_correlation)
	mut second_rfe := RFE.new(3, 1, subset_correlation)
	first_rfe.fit(data, target)!
	second_rfe.fit(data, target)!
	assert first_rfe.get_support()! == second_rfe.get_support()!
}

fn test_sequential_selectors_reject_invalid_parameters() {
	data, target := selection_data()
	mut bad_k := SequentialForwardSelector.new(0, subset_correlation)
	bad_k.fit(data, target) or {
		return
	}
	assert false, 'expected k=0 to be rejected'
	mut too_many := SequentialForwardSelector.new(5, subset_correlation)
	too_many.fit(data, target) or {
		return
	}
	assert false, 'expected k greater than feature count to be rejected'
	mut bad_step := RFE.new(2, 0, subset_correlation)
	bad_step.fit(data, target) or {
		return
	}
	assert false, 'expected step=0 to be rejected'
	mut non_finite := SequentialForwardSelector.new(1, nan_scorer)
	non_finite.fit(data, target) or {
		return
	}
	assert false, 'expected a non-finite scorer result to be rejected'
}

fn test_sequential_selectors_reject_invalid_data() {
	mut selector := SequentialForwardSelector.new(1, subset_correlation)
	selector.fit([[f64(1.0), math.nan()]], [f64(1.0)]) or {
		return
	}
	assert false, 'expected non-finite features to be rejected'
	mut rfe := RFE.new(1, 1, subset_correlation)
	rfe.fit([[f64(1.0), 2.0]], [f64(1.0)]) or {
		return
	}
	assert false, 'expected a mismatched target length to be rejected'
}
