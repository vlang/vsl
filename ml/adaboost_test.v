module ml

import math

fn test_adaboost_fits_separable_data() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]
	mut model := AdaBoostClassifier.new(10, 1.0) or {
		assert false, 'construction failed'
		return
	}
	model.fit(data, target) or {
		assert false, 'fit failed: ${err}'
		return
	}
	assert model.classes_ == [f64(0.0), 1.0]
	predictions := model.predict_many(data) or {
		assert false, 'predict failed: ${err}'
		return
	}
	for i, expected in target {
		assert predictions[i] == expected
	}
	assert model.predict([f64(2.5)])! == 0.0
	assert model.predict([f64(5.0)])! == 1.0
}

fn test_adaboost_scores_are_consistent() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]
	mut model := AdaBoostClassifier.new(5, 1.0)!
	model.fit(data, target)!
	for x in [f64(0.5), 2.0, 4.0, 9.0] {
		score := model.decision_function([x])!
		probabilities := model.predict_proba([x])!
		assert probabilities.len == 2
		assert math.abs(probabilities[0] + probabilities[1] - 1.0) < 1e-12
		assert probabilities[0] >= 0.0 && probabilities[0] <= 1.0
		assert probabilities[1] >= 0.0 && probabilities[1] <= 1.0
		if score >= 0.0 {
			assert probabilities[1] >= probabilities[0]
		} else {
			assert probabilities[0] >= probabilities[1]
		}
	}
}

fn test_adaboost_sorts_class_labels() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0]]
	target := [f64(2.0), 2.0, 1.0, 1.0]
	mut model := AdaBoostClassifier.new(5, 1.0)!
	model.fit(data, target)!
	assert model.classes_ == [f64(1.0), 2.0]
	assert model.predict([f64(1.0)])! == 2.0
	assert model.predict([f64(4.0)])! == 1.0
}

fn test_adaboost_weighted_fit() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]
	weights := [f64(2.0), 1.0, 1.0, 1.0, 1.0, 3.0]
	mut model := AdaBoostClassifier.new(8, 1.0)!
	model.fit_weighted(data, target, weights)!
	assert model.predict_many(data)! == target
}

fn test_adaboost_is_deterministic() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 1.0, 1.0, 0.0, 1.0]
	mut first := AdaBoostClassifier.new(6, 0.5)!
	mut second := AdaBoostClassifier.new(6, 0.5)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
	assert first.decision_function([f64(2.5)])! == second.decision_function([f64(2.5)])!
}

fn test_adaboost_rejects_zero_estimators() {
	AdaBoostClassifier.new(0, 1.0) or {
		return
	}
	assert false, 'expected zero estimators to be rejected'
}

fn test_adaboost_rejects_non_positive_learning_rate() {
	AdaBoostClassifier.new(2, 0.0) or {
		return
	}
	assert false, 'expected zero learning rate to be rejected'
}

fn test_adaboost_rejects_single_class() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(1.0)], [2.0]], [f64(0.0), 0.0]) or {
		return
	}
	assert false, 'expected a single class to be rejected'
}

fn test_adaboost_rejects_negative_weight() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit_weighted([[f64(1.0)], [2.0]], [f64(0.0), 1.0], [f64(-1.0), 1.0]) or {
		return
	}
	assert false, 'expected a negative weight to be rejected'
}

fn test_adaboost_rejects_mismatched_target() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(1.0)], [2.0]], [f64(0.0)]) or {
		return
	}
	assert false, 'expected a mismatched target length to be rejected'
}

fn test_adaboost_rejects_predict_before_fit() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.predict([f64(1.0)]) or {
		return
	}
	assert false, 'expected predict before fit to be rejected'
}

fn test_adaboost_midpoint_does_not_overflow() {
	data := [[f64(1e308)], [f64(1.5e308)]]
	target := [f64(0.0), 1.0]
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit(data, target)!
	predictions := model.predict_many(data)!
	assert predictions == target
}

fn test_adaboost_skips_tied_thresholds_on_constant_feature() {
	data := [[f64(0.0), 1.0], [0.0, 2.0], [0.0, 3.0], [0.0, 4.0]]
	target := [f64(1.0), 1.0, 0.0, 1.0]
	mut model := AdaBoostClassifier.new(3, 1.0)!
	model.fit(data, target)!
	assert model.learners.len > 0
	assert model.learners[0].stump.feature == 1, 'a constant feature must not supply a stump'
}

fn test_adaboost_failed_refit_preserves_metadata() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(0.0), 0.0], [0.0, 1.0]], [f64(10.0), 20.0])!
	model.fit_weighted([[f64(0.0)], [1.0]], [f64(100.0), 200.0], [f64(1e308), 1e308]) or {
		// The overflowing weight sum must be rejected.
	}
	assert model.classes_ == [f64(10.0), 20.0]
	assert model.n_features_in_ == 2
	assert model.majority == 10.0
	assert model.learners.len == 1
}

fn test_adaboost_perfect_stump_skips_weight_update() {
	mut model := AdaBoostClassifier.new(1, 100.0)!
	model.fit([[f64(0.0)], [1.0]], [f64(0.0), 1.0])!
	assert model.learners.len == 1
	assert model.predict_many([[f64(0.0)], [1.0]])! == [f64(0.0), 1.0]
}

fn test_adaboost_predict_rejects_non_finite_without_learners() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(1.0)], [1.0]], [f64(0.0), 1.0])!
	assert model.learners.len == 0
	assert model.predict([f64(1.0)])! == 0.0
	model.predict([math.nan()]) or {
		return
	}
	assert false, 'expected non-finite feature to be rejected by predict'
}

fn test_adaboost_predict_many_rejects_non_finite_without_learners() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(1.0)], [1.0]], [f64(0.0), 1.0])!
	model.predict_many([[math.nan()]]) or {
		return
	}
	assert false, 'expected non-finite feature to be rejected by predict_many'
}

fn test_adaboost_predict_many_rejects_empty_batch_before_fit() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.predict_many([]) or {
		return
	}
	assert false, 'expected unfitted model to reject an empty batch'
}

fn test_adaboost_predict_many_allows_empty_batch_after_fit() {
	mut model := AdaBoostClassifier.new(2, 1.0)!
	model.fit([[f64(0.0)], [1.0]], [f64(0.0), 1.0])!
	assert model.predict_many([])!.len == 0
}
