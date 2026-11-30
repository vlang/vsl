module metrics

import math

fn test_isotonic_merges_violating_blocks() {
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 1.0, 0.0, 1.0, 1.0], [f64(0.1), 0.2, 0.3, 0.4, 0.5]) or {
		assert false, 'isotonic fit failed: ${err}'
		return
	}
	predicted := calibrator.predict([f64(0.1), 0.3, 0.4, 0.5]) or {
		assert false, 'isotonic predict failed: ${err}'
		return
	}
	assert math.abs(predicted[0] - 0.0) < 1e-12
	assert math.abs(predicted[1] - 0.5) < 1e-12
	assert math.abs(predicted[2] - 1.0) < 1e-12
	assert math.abs(predicted[3] - 1.0) < 1e-12
	for i in 1 .. predicted.len {
		assert predicted[i] >= predicted[i - 1]
	}
}

fn test_isotonic_degenerate_labels() {
	mut zeros := IsotonicCalibrator{}
	zeros.fit([f64(0.0), 0.0, 0.0], [f64(0.2), 0.5, 0.9])!
	zero_predictions := zeros.predict([f64(0.0), 1.0])!
	for value in zero_predictions {
		assert value == 0.0
	}

	mut ones := IsotonicCalibrator{}
	ones.fit([f64(1.0), 1.0], [f64(0.2), 0.8])!
	for value in ones.predict([f64(0.0), 1.0])! {
		assert value == 1.0
	}
}

fn test_isotonic_requires_fit() {
	calibrator := IsotonicCalibrator{}
	calibrator.predict([f64(0.5)]) or {
		return
	}
	assert false, 'expected predict before fit to be rejected'
}

fn isotonic_cross_reference(y_true []f64, y_score []f64, train []int, test []int) []f64 {
	mut calibrator := IsotonicCalibrator{}
	mut train_true := []f64{len: train.len}
	mut train_score := []f64{len: train.len}
	for i, index in train {
		train_true[i] = y_true[index]
		train_score[i] = y_score[index]
	}
	calibrator.fit(train_true, train_score) or {
		panic('reference fit failed')
	}
	mut test_score := []f64{len: test.len}
	for i, index in test {
		test_score[i] = y_score[index]
	}
	return calibrator.predict(test_score) or {
		panic('reference predict failed')
	}
}

fn test_cross_calibrate_isotonic_matches_manual_folds() {
	y_true := [f64(0.0), 1.0, 0.0, 1.0, 0.0, 1.0]
	y_score := [f64(0.1), 0.9, 0.3, 0.6, 0.2, 0.8]
	folds := [[0, 1], [2, 3], [4, 5]]
	result := cross_calibrate(.isotonic, y_true, y_score, folds) or {
		assert false, 'cross calibration failed: ${err}'
		return
	}
	for fold_index, fold in folds {
		mut train := []int{}
		for i in 0 .. y_true.len {
			if i !in fold {
				train << i
			}
		}
		expected := isotonic_cross_reference(y_true, y_score, train, fold)
		for i, index in fold {
			assert math.abs(result[index] - expected[i]) < 1e-12
		}
	}
}

fn test_cross_calibrate_sigmoid_matches_manual_fold() {
	y_true := [f64(0.0), 1.0, 0.0, 1.0, 0.0, 1.0]
	y_score := [f64(0.1), 0.9, 0.3, 0.6, 0.2, 0.8]
	fold := [0, 1]
	folds := [fold, [2, 3], [4, 5]]
	mut calibrator := SigmoidCalibrator{}
	mut train_true := []f64{len: 4}
	mut train_score := []f64{len: 4}
	mut index := 0
	for i in 0 .. y_true.len {
		if i !in fold {
			train_true[index] = y_true[i]
			train_score[index] = y_score[i]
			index++
		}
	}
	calibrator.fit(train_true, train_score)!
	expected := calibrator.predict([f64(0.1), 0.9])!
	result := cross_calibrate(.sigmoid, y_true, y_score, folds) or {
		assert false, 'cross calibration failed: ${err}'
		return
	}
	assert math.abs(result[0] - expected[0]) < 1e-12
	assert math.abs(result[1] - expected[1]) < 1e-12
}

fn cross_fold_data() ([]f64, []f64) {
	return [f64(0.0), 1.0, 0.0, 1.0], [f64(0.1), 0.9, 0.3, 0.6]
}

fn test_cross_calibrate_rejects_empty_fold() {
	y_true, y_score := cross_fold_data()
	cross_calibrate(.isotonic, y_true, y_score, [[], [0, 1, 2, 3]]) or {
		return
	}
	assert false, 'expected an empty fold to be rejected'
}

fn test_cross_calibrate_rejects_overlapping_folds() {
	y_true, y_score := cross_fold_data()
	cross_calibrate(.isotonic, y_true, y_score, [[0, 1], [1, 2, 3]]) or {
		return
	}
	assert false, 'expected overlapping folds to be rejected'
}

fn test_cross_calibrate_rejects_incomplete_partition() {
	y_true, y_score := cross_fold_data()
	cross_calibrate(.isotonic, y_true, y_score, [[0, 1]]) or {
		return
	}
	assert false, 'expected an incomplete partition to be rejected'
}

fn test_cross_calibrate_rejects_out_of_range_index() {
	y_true, y_score := cross_fold_data()
	cross_calibrate(.isotonic, y_true, y_score, [[0, 1, 9]]) or {
		return
	}
	assert false, 'expected an out-of-range index to be rejected'
}

fn test_calibration_rejects_non_binary_labels() {
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 2.0], [f64(0.1), 0.2]) or {
		return
	}
	assert false, 'expected non-binary labels to be rejected'
}

fn test_calibration_rejects_nan_scores() {
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 1.0], [math.nan(), 0.2]) or {
		return
	}
	assert false, 'expected non-finite scores to be rejected'
}

fn test_isotonic_interpolates_between_knots() {
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 1.0], [f64(0.0), 2.0])!
	predicted := calibrator.predict([f64(0.5), 1.0, 1.5])!
	assert math.abs(predicted[0] - 0.25) < 1e-12
	assert math.abs(predicted[1] - 0.5) < 1e-12
	assert math.abs(predicted[2] - 0.75) < 1e-12
}

fn test_isotonic_aggregates_tied_scores() {
	mut forward := IsotonicCalibrator{}
	forward.fit([f64(0.0), 1.0], [f64(0.5), 0.5])!
	forward_predictions := forward.predict([f64(0.5)])!
	assert math.abs(forward_predictions[0] - 0.5) < 1e-12

	mut reversed := IsotonicCalibrator{}
	reversed.fit([f64(1.0), 0.0], [f64(0.5), 0.5])!
	reversed_predictions := reversed.predict([f64(0.5)])!
	assert math.abs(reversed_predictions[0] - 0.5) < 1e-12

	mut uneven := IsotonicCalibrator{}
	uneven.fit([f64(0.0), 0.0, 1.0], [f64(0.5), 0.5, 0.5])!
	uneven_predictions := uneven.predict([f64(0.5)])!
	assert math.abs(uneven_predictions[0] - 1.0 / 3.0) < 1e-12
}

fn test_isotonic_preserves_pooled_interval_endpoints() {
	// The four-point example from the review: score 1 sits inside a pooled interval.
	mut four := IsotonicCalibrator{}
	four.fit([f64(0.0), 1.0, 0.0, 1.0], [f64(0.0), 1.0, 2.0, 3.0])!
	assert math.abs(four.predict([f64(1.0)])![0] - 0.5) < 1e-12

	// A non-leading pooled interval exposes the missing lower endpoint.
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 1.0, 0.0, 1.0, 0.0], [f64(0.0), 1.0, 2.0, 3.0, 4.0])!
	predicted := calibrator.predict([f64(1.0), 2.0, 3.0, 4.0])!
	assert math.abs(predicted[0] - 0.5) < 1e-12
	assert math.abs(predicted[1] - 0.5) < 1e-12
	assert math.abs(predicted[2] - 0.5) < 1e-12
	assert math.abs(predicted[3] - 0.5) < 1e-12
}

fn test_isotonic_predict_extreme_scores_without_overflow() {
	mut calibrator := IsotonicCalibrator{}
	calibrator.fit([f64(0.0), 1.0], [f64(-1e308), 1e308])!
	predicted := calibrator.predict([f64(0.0), 9e307])!
	assert math.abs(predicted[0] - 0.5) < 1e-12
	assert !math.is_nan(predicted[1])
	assert math.abs(predicted[1] - 0.95) < 1e-12
}
