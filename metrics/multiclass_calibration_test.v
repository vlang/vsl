module metrics

import math

fn multiclass_test_data() ([]int, [][]f64) {
	return [0, 0, 0, 1, 1, 1, 2, 2, 2], [
		[0.9, 0.05, 0.05],
		[0.8, 0.1, 0.1],
		[0.7, 0.2, 0.1],
		[0.1, 0.8, 0.1],
		[0.2, 0.7, 0.1],
		[0.1, 0.9, 0.0],
		[0.05, 0.05, 0.9],
		[0.1, 0.1, 0.8],
		[0.0, 0.2, 0.8],
	]
}

fn normalized_rows(scores [][]f64) [][]f64 {
	mut result := [][]f64{len: scores.len}
	for i, row in scores {
		mut total := 0.0
		for value in row {
			total += value
		}
		result[i] = row.map(it / total)
	}
	return result
}

fn test_multiclass_calibration_normalizes_rows() {
	labels, scores := multiclass_test_data()
	for method in [CalibrationMethod.sigmoid, .isotonic] {
		mut calibrator := MulticlassCalibrator{}
		calibrator.fit(method, labels, scores)!
		probabilities := calibrator.predict(scores)!
		assert probabilities.len == scores.len
		for row in probabilities {
			assert row.len == 3
			mut total := 0.0
			for probability in row {
				assert probability >= 0.0 && probability <= 1.0
				total += probability
			}
			assert math.abs(total - 1.0) < 1e-12
		}
	}
}

fn test_multiclass_calibration_reduces_brier_score() {
	labels, scores := multiclass_test_data()
	raw_brier := multiclass_brier_score(labels, normalized_rows(scores))!
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, labels, scores)!
	calibrated := calibrator.predict(scores)!
	calibrated_brier := multiclass_brier_score(labels, calibrated)!
	assert calibrated_brier <= raw_brier
}

fn test_multiclass_calibration_handles_absent_class() {
	labels := [0, 0, 1, 1]
	scores := [[0.9, 0.1, 0.0], [0.8, 0.2, 0.0], [0.2, 0.8, 0.0], [0.1, 0.9, 0.0]]
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, labels, scores)!
	assert calibrator.is_constant[2]
	probabilities := calibrator.predict(scores)!
	for row in probabilities {
		assert row[2] == 0.0
	}
}

fn test_multiclass_calibration_rejects_mismatched_lengths() {
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, [0, 1], [[1.0, 0.0]]) or {
		assert err.msg().contains('equal lengths')
		return
	}
	assert false, 'mismatched lengths should be rejected'
}

fn test_multiclass_calibration_rejects_out_of_range_label() {
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, [0, 2], [[1.0, 0.0], [0.0, 1.0]]) or {
		assert err.msg().contains('class indices')
		return
	}
	assert false, 'out-of-range labels should be rejected'
}

fn test_multiclass_calibration_rejects_non_finite_score() {
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, [0, 1], [[1.0, 0.0], [math.nan(), 1.0]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'non-finite scores should be rejected'
}

fn test_multiclass_calibration_rejects_prediction_before_fit() {
	calibrator := MulticlassCalibrator{}
	_ := calibrator.predict([[0.5, 0.5]]) or {
		assert err.msg().contains('fitted')
		return
	}
	assert false, 'prediction before fit should be rejected'
}

fn test_multiclass_calibration_rejects_wrong_prediction_width() {
	labels, scores := multiclass_test_data()
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, labels, scores)!
	_ := calibrator.predict([[0.5, 0.5]]) or {
		assert err.msg().contains('entries')
		return
	}
	assert false, 'wrong prediction width should be rejected'
}

fn test_multiclass_brier_score_reference_values() {
	assert multiclass_brier_score([0, 1], [[1.0, 0.0], [0.0, 1.0]])! == 0.0
	score := multiclass_brier_score([0, 1], [[0.5, 0.5], [0.5, 0.5]])!
	assert math.abs(score - 0.5) < 1e-12
}

fn test_multiclass_calibration_predict_rejects_non_finite_on_constant_class() {
	labels := [0, 0, 1, 1]
	scores := [[0.9, 0.1, 0.0], [0.8, 0.2, 0.0], [0.2, 0.8, 0.0], [0.1, 0.9, 0.0]]
	mut calibrator := MulticlassCalibrator{}
	calibrator.fit(.sigmoid, labels, scores)!
	assert calibrator.is_constant[2]
	_ := calibrator.predict([[0.9, 0.1, math.nan()]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'non-finite score on constant class should be rejected'
}

fn test_multiclass_brier_score_rejects_nan_probability() {
	_ := multiclass_brier_score([0, 1], [[1.0, 0.0], [math.nan(), 1.0]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'NaN probability should be rejected'
}

fn test_multiclass_brier_score_rejects_inf_probability() {
	_ := multiclass_brier_score([0, 1], [[1.0, 0.0], [0.0, math.inf(1)]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'Inf probability should be rejected'
}
