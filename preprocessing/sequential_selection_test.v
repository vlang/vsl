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

fn prefer_two_scorer(_ [][]f64, _ []f64, features []int) !f64 {
	mut total := 0.0
	for feature in features {
		if feature == 2 {
			total += 10.0
		}
		if feature == 0 {
			total += 1.0
		}
	}
	return total
}

fn test_sfs_support_keeps_original_column_order() {
	data, target := selection_data()
	mut selector := SequentialForwardSelector.new(2, prefer_two_scorer)
	selector.fit(data, target) or {
		assert false, 'SFS fit failed: ${err}'
		return
	}
	// Feature 2 is chosen first, but support_ must be sorted for transform.
	assert selector.scores_ == [f64(10.0), 11.0]
	assert selector.get_support()! == [0, 2]
	transformed := selector.transform(data)!
	assert transformed[0] == [data[0][0], data[0][2]]
	assert selector.get_feature_names_out(['a', 'b', 'c', 'd'])! == ['a', 'c']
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

fn test_rfe_step_removes_multiple_features_per_round() {
	data, target := selection_data()
	mut selector := RFE.new(2, 4, subset_correlation)
	selector.fit(data, target) or {
		assert false, 'RFE step fit failed: ${err}'
		return
	}
	assert selector.get_support()! == [0, 1]
	assert selector.scores_.len == 3
	// Batch removal ranks all four leave-one-out scores at once: the first two
	// recorded scores must be the two largest scores of the initial round.
	mut expected := []f64{len: 4}
	for removed in 0 .. 4 {
		mut trial := []int{}
		for feature in 0 .. 4 {
			if feature != removed {
				trial << feature
			}
		}
		expected[removed] = subset_correlation(data, target, trial)!
	}
	expected.sort()
	assert selector.scores_[0] == expected[3]
	assert selector.scores_[1] == expected[2]
	assert selector.scores_[2] == subset_correlation(data, target, [0, 1])!
}

fn test_rfe_step_larger_than_remaining_features_is_clamped() {
	data, target := selection_data()
	mut selector := RFE.new(3, 10, subset_correlation)
	selector.fit(data, target) or {
		assert false, 'RFE clamped step fit failed: ${err}'
		return
	}
	assert selector.get_support()! == [0, 1, 2]
	assert selector.scores_.len == 2
}

fn test_rfe_rejects_non_finite_final_score() {
	data, target := selection_data()
	mut selector := RFE.new(4, 1, nan_scorer)
	selector.fit(data, target) or {
		assert err.msg().contains('final score is not finite')
		return
	}
	assert false, 'expected the non-finite final score to be rejected'
}

fn test_sfs_rejects_zero_k() {
	data, target := selection_data()
	mut selector := SequentialForwardSelector.new(0, subset_correlation)
	selector.fit(data, target) or {
		assert err.msg().contains('positive')
		return
	}
	assert false, 'expected k=0 to be rejected'
}

fn test_sfs_rejects_k_above_feature_count() {
	data, target := selection_data()
	mut selector := SequentialForwardSelector.new(5, subset_correlation)
	selector.fit(data, target) or {
		assert err.msg().contains('exceeds the feature count')
		return
	}
	assert false, 'expected k greater than feature count to be rejected'
}

fn test_rfe_rejects_zero_step() {
	data, target := selection_data()
	mut selector := RFE.new(2, 0, subset_correlation)
	selector.fit(data, target) or {
		assert err.msg().contains('positive')
		return
	}
	assert false, 'expected step=0 to be rejected'
}

fn test_sfs_rejects_non_finite_scorer() {
	data, target := selection_data()
	mut selector := SequentialForwardSelector.new(1, nan_scorer)
	selector.fit(data, target) or {
		assert err.msg().contains('non-finite')
		return
	}
	assert false, 'expected a non-finite scorer result to be rejected'
}

fn test_sfs_rejects_non_finite_features() {
	mut selector := SequentialForwardSelector.new(1, subset_correlation)
	selector.fit([[f64(1.0), math.nan()]], [f64(1.0)]) or {
		assert err.msg().contains('non-finite')
		return
	}
	assert false, 'expected non-finite features to be rejected'
}

fn test_rfe_rejects_target_length_mismatch() {
	mut selector := RFE.new(1, 1, subset_correlation)
	selector.fit([[f64(1.0), 2.0]], [f64(1.0), 2.0]) or {
		assert err.msg().contains('one value per data row')
		return
	}
	assert false, 'expected a mismatched target length to be rejected'
}
