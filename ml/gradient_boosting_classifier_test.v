module ml

fn classifier_test_data() ([][]f64, []f64) {
	mut data := [][]f64{}
	mut target := []f64{}
	for i in 0 .. 30 {
		x := f64(i) * 0.1 - 1.5
		data << [x]
		target << if x < 0.0 { 2.0 } else { 7.0 }
	}
	return data, target
}

fn test_gradient_boosting_classifier_separates_threshold() {
	data, target := classifier_test_data()
	mut model := GradientBoostingClassifier.new(
		n_estimators:  20
		learning_rate: 0.3
		max_depth:     2
	)!
	model.fit(data, target)!
	assert model.classes == [f64(2.0), 7.0]
	accuracy := model.score(data, target)!
	assert accuracy > 0.95, 'accuracy was ${accuracy}'
	assert model.predict_proba([-1.0])! < 0.5
	assert model.predict_proba([1.0])! > 0.5
	assert model.predict([-1.0])! == 2.0
	assert model.predict([1.0])! == 7.0
}

fn test_gradient_boosting_classifier_handles_unsorted_labels() {
	// Labels alternate, so a unique-class scan that assumes grouping would
	// report more than two classes.
	data := [[0.0], [1.0], [2.0], [3.0]]
	target := [1.0, -1.0, 1.0, -1.0]
	mut model := GradientBoostingClassifier.new(n_estimators: 10)!
	model.fit(data, target)!
	assert model.classes == [f64(-1.0), 1.0]
	for row in data {
		probability := model.predict_proba(row)!
		assert probability >= 0.0 && probability <= 1.0
	}
}

fn test_gradient_boosting_classifier_is_deterministic() {
	data, target := classifier_test_data()
	mut first := GradientBoostingClassifier.new(n_estimators: 5)!
	mut second := GradientBoostingClassifier.new(n_estimators: 5)!
	first.fit(data, target)!
	second.fit(data, target)!
	assert first.predict_many(data)! == second.predict_many(data)!
}

fn test_gradient_boosting_classifier_rejects_three_classes() {
	mut model := GradientBoostingClassifier.new(n_estimators: 5)!
	model.fit([[0.0], [1.0], [2.0]], [0.0, 1.0, 2.0]) or {
		return
	}
	assert false, 'three classes should be rejected'
}

fn test_gradient_boosting_classifier_rejects_mismatched_target() {
	mut model := GradientBoostingClassifier.new(n_estimators: 5)!
	model.fit([[0.0], [1.0]], [0.0]) or {
		return
	}
	assert false, 'mismatched target length should be rejected'
}

fn test_gradient_boosting_classifier_rejects_prediction_before_fit() {
	model := GradientBoostingClassifier.new(n_estimators: 5)!
	model.predict([0.0]) or {
		assert err.msg().contains('not fitted')
		return
	}
	assert false, 'prediction before fit should be rejected'
}

fn test_gradient_boosting_classifier_predict_many_empty_requires_fitted() {
	mut model := GradientBoostingClassifier.new(n_estimators: 5)!
	model.predict_many([][]f64{}) or {
		assert err.msg().contains('not fitted')
		model.fit([[0.0], [1.0]], [0.0, 1.0])!
		assert model.predict_many([][]f64{})!.len == 0
		return
	}
	assert false, 'predict_many on empty batch before fit should be rejected'
}

fn test_gradient_boosting_classifier_treats_signed_zeros_as_one_class() {
	data := [[0.0], [1.0], [2.0], [3.0]]
	target := [-0.0, 0.0, 1.0, 1.0]
	mut model := GradientBoostingClassifier.new(n_estimators: 5)!
	model.fit(data, target)!
	assert model.classes == [f64(0.0), 1.0]
	assert model.predict([0.0])! == 0.0
	assert model.predict([3.0])! == 1.0
}
