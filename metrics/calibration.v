module metrics

import math
import vsl.errors

// CalibrationMethod selects the model used to map decision scores to
// probabilities in cross_calibrate.
pub enum CalibrationMethod {
	sigmoid
	isotonic
}

struct IsotonicBlock {
	sum    f64
	weight int
	lo     f64
	hi     f64
}

// IsotonicCalibrator fits a non-decreasing step mapping from decision scores to
// probabilities with the pool-adjacent-violators algorithm. Predictions are
// linearly interpolated between the fitted knots and clamped outside the
// training score range.
pub struct IsotonicCalibrator {
pub mut:
	knots  []f64
	values []f64
mut:
	fitted bool
}

fn calibration_check(y_true []f64, y_score []f64) ! {
	if y_true.len == 0 || y_true.len != y_score.len {
		return errors.error('calibration labels and scores must have equal non-zero lengths',
			.einval)
	}
	for i, value in y_true {
		if value != 0.0 && value != 1.0 {
			return errors.error('calibration labels must be binary', .einval)
		}
		if math.is_nan(value) || math.is_inf(value, 0) || math.is_nan(y_score[i])
			|| math.is_inf(y_score[i], 0) {
			return errors.error('calibration inputs must be finite', .einval)
		}
	}
}

struct ScoredLabel {
	score f64
	label f64
}

fn compare_scored_labels(a &ScoredLabel, b &ScoredLabel) int {
	if a.score < b.score {
		return -1
	}
	if a.score > b.score {
		return 1
	}
	return 0
}

// fit estimates the isotonic regression of the binary labels on the scores.
pub fn (mut calibrator IsotonicCalibrator) fit(y_true []f64, y_score []f64) ! {
	calibration_check(y_true, y_score) or {
		return err
	}
	mut observations := []ScoredLabel{cap: y_true.len}
	for i, label in y_true {
		observations << ScoredLabel{y_score[i], label}
	}
	observations.sort_with_compare(compare_scored_labels)

	mut blocks := []IsotonicBlock{}
	mut start := 0
	for start < observations.len {
		score := observations[start].score
		mut sum := 0.0
		mut weight := 0
		mut end := start
		for end < observations.len && observations[end].score == score {
			sum += observations[end].label
			weight++
			end++
		}
		blocks << IsotonicBlock{
			sum:    sum
			weight: weight
			lo:     score
			hi:     score
		}
		start = end
		for blocks.len > 1 {
			last := blocks.len - 1
			previous := last - 1
			if blocks[previous].sum / f64(blocks[previous].weight) <=
				blocks[last].sum / f64(blocks[last].weight) {
				break
			}
			merged := IsotonicBlock{
				sum:    blocks[previous].sum + blocks[last].sum
				weight: blocks[previous].weight + blocks[last].weight
				lo:     blocks[previous].lo
				hi:     blocks[last].hi
			}
			blocks[previous] = merged
			blocks.pop()
		}
	}

	mut knots := []f64{}
	mut values := []f64{}
	for block in blocks {
		level := block.sum / f64(block.weight)
		knots << block.lo
		values << level
		if block.hi != block.lo {
			knots << block.hi
			values << level
		}
	}
	calibrator.knots = knots
	calibrator.values = values
	calibrator.fitted = true
}

fn interpolation_fraction(score f64, lower f64, upper f64) f64 {
	span := upper - lower
	if span == 0.0 {
		return 0.0
	}
	if math.is_inf(span, 0) {
		// Halve before subtracting so extreme finite endpoints cannot overflow.
		lower_half := lower * 0.5
		return (score * 0.5 - lower_half) / (upper * 0.5 - lower_half)
	}
	return (score - lower) / span
}

// predict returns calibrated probabilities for decision scores.
pub fn (calibrator &IsotonicCalibrator) predict(y_score []f64) ![]f64 {
	if !calibrator.fitted || calibrator.knots.len == 0 {
		return errors.error('IsotonicCalibrator must be fitted before predict', .efailed)
	}
	mut probabilities := []f64{len: y_score.len}
	for i, score in y_score {
		if math.is_nan(score) || math.is_inf(score, 0) {
			return errors.error('calibration scores must be finite', .einval)
		}
		if score <= calibrator.knots[0] {
			probabilities[i] = calibrator.values[0]
			continue
		}
		if score >= calibrator.knots[calibrator.knots.len - 1] {
			probabilities[i] = calibrator.values[calibrator.values.len - 1]
			continue
		}
		// Lower-bound search: first knot not less than score. The endpoint
		// clamps above already handle scores outside the knot range, so the
		// found upper knot is always strictly greater than score here.
		mut low := 1
		mut high := calibrator.knots.len - 1
		for low < high {
			middle := low + (high - low) / 2
			if calibrator.knots[middle] < score {
				low = middle + 1
			} else {
				high = middle
			}
		}
		upper := low
		lower := upper - 1
		fraction := interpolation_fraction(score, calibrator.knots[lower], calibrator.knots[upper])
		probabilities[i] = calibrator.values[lower] + fraction *
			(calibrator.values[upper] - calibrator.values[lower])
	}
	return probabilities
}

fn calibration_subset(values []f64, indices []int) []f64 {
	mut result := []f64{len: indices.len}
	for i, index in indices {
		result[i] = values[index]
	}
	return result
}

// cross_calibrate fits a calibrator on all samples outside each fold and
// predicts the held-out samples. Folds are supplied by the caller, so no
// validation label can be used during fitting. Each sample must appear in
// exactly one fold.
pub fn cross_calibrate(method CalibrationMethod, y_true []f64, y_score []f64, folds [][]int) ![]f64 {
	calibration_check(y_true, y_score) or {
		return err
	}
	if folds.len == 0 {
		return errors.error('cross_calibrate requires at least one fold', .einval)
	}
	mut fold_of := []int{len: y_true.len, init: -1}
	for fold_index, fold in folds {
		if fold.len == 0 {
			return errors.error('cross_calibrate folds must not be empty', .einval)
		}
		for index in fold {
			if index < 0 || index >= y_true.len || fold_of[index] != -1 {
				return errors.error('cross_calibrate folds must partition the samples', .einval)
			}
			fold_of[index] = fold_index
		}
	}
	for assigned in fold_of {
		if assigned < 0 {
			return errors.error('cross_calibrate folds must partition the samples', .einval)
		}
	}

	mut result := []f64{len: y_true.len}
	for fold_index, fold in folds {
		mut train := []int{}
		for index in 0 .. y_true.len {
			if fold_of[index] != fold_index {
				train << index
			}
		}
		if train.len == 0 {
			return errors.error('cross_calibrate training folds must not be empty', .einval)
		}
		train_true := calibration_subset(y_true, train)
		train_score := calibration_subset(y_score, train)
		test_score := calibration_subset(y_score, fold)
		match method {
			.sigmoid {
				mut calibrator := SigmoidCalibrator{}
				calibrator.fit(train_true, train_score) or {
					return err
				}
				predicted := calibrator.predict(test_score) or {
					return err
				}
				for i, index in fold {
					result[index] = predicted[i]
				}
			}
			.isotonic {
				mut calibrator := IsotonicCalibrator{}
				calibrator.fit(train_true, train_score) or {
					return err
				}
				predicted := calibrator.predict(test_score) or {
					return err
				}
				for i, index in fold {
					result[index] = predicted[i]
				}
			}
		}
	}
	return result
}
