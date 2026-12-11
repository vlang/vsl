module metrics

import math
import vsl.errors

// MulticlassCalibrator applies one-vs-rest calibration to multiclass scores.
// Each class's score is calibrated against the binary indicator "this sample
// belongs to the class", and the calibrated probabilities are normalized to
// sum to one. Classes absent from the training labels keep their base rate.
pub struct MulticlassCalibrator {
pub mut:
	method               CalibrationMethod
	n_classes            int
	sigmoid              []SigmoidCalibrator
	isotonic             []IsotonicCalibrator
	constant_probability []f64
	is_constant          []bool
}

// fit trains one binary calibrator per class. Labels are class indices in
// `[0, n_classes)` and every score row must have the same length.
pub fn (mut calibrator MulticlassCalibrator) fit(method CalibrationMethod, y_true []int, y_score [][]f64) ! {
	if y_score.len == 0 {
		return errors.error('multiclass calibration requires at least one sample', .einval)
	}
	if y_true.len != y_score.len {
		return errors.error('multiclass labels and scores must have equal lengths', .einval)
	}
	n_classes := y_score[0].len
	if n_classes < 2 {
		return errors.error('multiclass calibration requires at least two classes', .einval)
	}
	for row in y_score {
		if row.len != n_classes {
			return errors.error('every score row must have ${n_classes} entries', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('multiclass scores must be finite', .einval)
			}
		}
	}
	for label in y_true {
		if label < 0 || label >= n_classes {
			return errors.error('multiclass labels must be class indices', .einval)
		}
	}

	calibrator.method = method
	calibrator.n_classes = n_classes
	calibrator.sigmoid = []SigmoidCalibrator{len: n_classes}
	calibrator.isotonic = []IsotonicCalibrator{len: n_classes}
	calibrator.constant_probability = []f64{len: n_classes}
	calibrator.is_constant = []bool{len: n_classes}
	for class in 0 .. n_classes {
		mut binary_true := []f64{len: y_true.len}
		mut binary_score := []f64{len: y_true.len}
		mut positives := 0
		for index in 0 .. y_true.len {
			if y_true[index] == class {
				binary_true[index] = 1.0
				positives++
			}
			binary_score[index] = y_score[index][class]
		}
		if positives == 0 || positives == y_true.len {
			calibrator.is_constant[class] = true
			calibrator.constant_probability[class] = f64(positives) / f64(y_true.len)
			continue
		}
		match method {
			.sigmoid {
				mut binary := SigmoidCalibrator{}
				binary.fit(binary_true, binary_score)!
				calibrator.sigmoid[class] = binary
			}
			.isotonic {
				mut binary := IsotonicCalibrator{}
				binary.fit(binary_true, binary_score)!
				calibrator.isotonic[class] = binary
			}
		}
	}
}

// predict returns normalized calibrated probabilities for each score row.
pub fn (calibrator &MulticlassCalibrator) predict(y_score [][]f64) ![][]f64 {
	if calibrator.n_classes == 0 {
		return errors.error('MulticlassCalibrator must be fitted before predict', .efailed)
	}
	mut result := [][]f64{len: y_score.len}
	for sample, row in y_score {
		if row.len != calibrator.n_classes {
			return errors.error('every score row must have ${calibrator.n_classes} entries',
				.einval)
		}
		mut probabilities := []f64{len: calibrator.n_classes}
		for class in 0 .. calibrator.n_classes {
			if math.is_nan(row[class]) || math.is_inf(row[class], 0) {
				return errors.error('multiclass scores must be finite', .einval)
			}
			mut probability := 0.0
			if calibrator.is_constant[class] {
				probability = calibrator.constant_probability[class]
			} else {
				single := if calibrator.method == .sigmoid {
					calibrator.sigmoid[class].predict([row[class]])!
				} else {
					calibrator.isotonic[class].predict([row[class]])!
				}
				probability = single[0]
			}
			probabilities[class] = math.max(0.0, math.min(1.0, probability))
		}
		mut total := 0.0
		for probability in probabilities {
			total += probability
		}
		if total <= 0.0 {
			for class in 0 .. calibrator.n_classes {
				probabilities[class] = 1.0 / f64(calibrator.n_classes)
			}
		} else {
			for class in 0 .. calibrator.n_classes {
				probabilities[class] /= total
			}
		}
		result[sample] = probabilities
	}
	return result
}

// multiclass_brier_score returns the mean squared error between probability
// rows and one-hot class indicators (lower is better).
pub fn multiclass_brier_score(y_true []int, y_prob [][]f64) !f64 {
	if y_prob.len == 0 {
		return errors.error('brier score requires at least one sample', .einval)
	}
	if y_true.len != y_prob.len {
		return errors.error('labels and probabilities must have equal lengths', .einval)
	}
	n_classes := y_prob[0].len
	if n_classes == 0 {
		return errors.error('probability rows must not be empty', .einval)
	}
	mut total := 0.0
	for sample, row in y_prob {
		if row.len != n_classes {
			return errors.error('every probability row must have ${n_classes} entries',
				.einval)
		}
		if y_true[sample] < 0 || y_true[sample] >= n_classes {
			return errors.error('labels must be class indices', .einval)
		}
		for class in 0 .. n_classes {
			if math.is_nan(row[class]) || math.is_inf(row[class], 0) {
				return errors.error('probabilities must be finite', .einval)
			}
			expected := if y_true[sample] == class { 1.0 } else { 0.0 }
			delta := row[class] - expected
			total += delta * delta
		}
	}
	return total / f64(y_prob.len)
}
