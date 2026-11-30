module ml

import math
import vsl.errors

struct DecisionStump {
	feature   int
	threshold f64
	polarity  int
}

struct WeakLearner {
	stump DecisionStump
	alpha f64
}

// AdaBoostClassifier combines weighted decision stumps with the discrete
// AdaBoost update. It supports binary labels in any order and deterministic
// fitting: features, thresholds, and polarities are scanned in ascending order.
@[heap]
pub struct AdaBoostClassifier {
mut:
	learners []WeakLearner
	majority f64
	fitted   bool
pub:
	n_estimators  int
	learning_rate f64 = 1.0
pub mut:
	n_features_in_ int
	classes_       []f64
}

// new constructs an unfitted classifier with at least one estimator and a
// positive, finite learning rate.
pub fn AdaBoostClassifier.new(n_estimators int, learning_rate f64) !&AdaBoostClassifier {
	if n_estimators < 1 {
		return errors.error('AdaBoost requires at least one estimator', .einval)
	}
	if math.is_nan(learning_rate) || math.is_inf(learning_rate, 0) || learning_rate <= 0.0 {
		return errors.error('AdaBoost learning rate must be positive and finite', .einval)
	}
	return &AdaBoostClassifier{ n_estimators: n_estimators, learning_rate: learning_rate }
}

fn count_label(values []f64, label f64) int {
	mut count := 0
	for value in values {
		if value == label {
			count++
		}
	}
	return count
}

fn fit_stump(data [][]f64, encoded []f64, weights []f64) DecisionStump {
	mut best := DecisionStump{-1, 0.0, 1}
	mut best_error := math.inf(1)
	features := data[0].len
	for feature in 0 .. features {
		mut values := []f64{cap: data.len}
		for row in data {
			values << row[feature]
		}
		values.sort()
		for i in 1 .. values.len {
			if values[i] == values[i - 1] {
				continue
			}
			threshold := values[i - 1] * 0.5 + values[i] * 0.5
			for polarity in [1, -1] {
				mut weighted_error := 0.0
				for row_index, row in data {
					prediction := if row[feature] <= threshold { 1 } else { -1 }
					if prediction * polarity != encoded[row_index] {
						weighted_error += weights[row_index]
					}
				}
				if weighted_error < best_error {
					best = DecisionStump{feature, threshold, polarity}
					best_error = weighted_error
				}
			}
		}
	}
	return best
}

fn stump_predict(stump DecisionStump, row []f64) f64 {
	if stump.feature < 0 {
		return 1.0
	}
	raw := if row[stump.feature] <= stump.threshold { 1.0 } else { -1.0 }
	return raw * f64(stump.polarity)
}

struct PreparedLabels {
	classes  []f64
	features int
	majority f64
	encoded  []f64
}

fn prepare_labels(data [][]f64, target []f64, weights []f64) !PreparedLabels {
	if data.len == 0 || target.len != data.len || weights.len != data.len {
		return errors.error('AdaBoost requires matching non-empty samples, labels, and weights',
			.einval)
	}
	features := data[0].len
	if features == 0 {
		return errors.error('AdaBoost requires at least one feature', .einval)
	}
	for row in data {
		if row.len != features {
			return errors.error('AdaBoost rows must have equal length', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('AdaBoost features must be finite', .einval)
			}
		}
	}
	mut classes := []f64{}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('AdaBoost labels must be finite', .einval)
		}
		if value !in classes {
			classes << value
		}
	}
	if classes.len != 2 {
		return errors.error('AdaBoost requires exactly two classes', .einval)
	}
	classes.sort()
	mut total_weight := 0.0
	for weight in weights {
		if math.is_nan(weight) || math.is_inf(weight, 0) || weight < 0.0 {
			return errors.error('AdaBoost weights must be finite and non-negative', .einval)
		}
		total_weight += weight
	}
	if total_weight <= 0.0 {
		return errors.error('AdaBoost weight sum must be positive', .einval)
	}
	majority := if count_label(target, classes[0]) >= count_label(target, classes[1]) {
		classes[0]
	} else {
		classes[1]
	}
	mut encoded := []f64{len: target.len}
	for i, label in target {
		encoded[i] = if label == classes[0] { -1.0 } else { 1.0 }
	}
	return PreparedLabels{classes, features, majority, encoded}
}

fn normalized_weights(weights []f64) ![]f64 {
	mut total := 0.0
	for weight in weights {
		total += weight
	}
	if total <= 0.0 || !finite_weight(total) {
		return errors.error('AdaBoost weight update is not normalizable', .efailed)
	}
	mut result := []f64{len: weights.len}
	for i, weight in weights {
		result[i] = weight / total
	}
	return result
}

fn finite_weight(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

// fit trains on uniformly weighted samples.
pub fn (mut model AdaBoostClassifier) fit(data [][]f64, target []f64) ! {
	uniform := []f64{len: data.len, init: 1.0}
	model.fit_weighted(data, target, uniform) or {
		return err
	}
}

// fit_weighted trains with non-negative per-sample weights.
pub fn (mut model AdaBoostClassifier) fit_weighted(data [][]f64, target []f64, weights []f64) ! {
	prepared := prepare_labels(data, target, weights) or {
		return err
	}
	encoded := prepared.encoded
	mut current := normalized_weights(weights) or {
		return err
	}
	mut learners := []WeakLearner{}
	for _ in 0 .. model.n_estimators {
		stump := fit_stump(data, encoded, current)
		if stump.feature < 0 {
			break
		}
		mut weighted_error := 0.0
		for i, row in data {
			if stump_predict(stump, row) != encoded[i] {
				weighted_error += current[i]
			}
		}
		if weighted_error >= 0.5 {
			break
		}
		clamped_error := math.max(weighted_error, 1e-12)
		alpha := model.learning_rate * 0.5 * math.log((1.0 - clamped_error) / clamped_error)
		learners << WeakLearner{stump, alpha}
		if weighted_error == 0.0 {
			break
		}
		mut next := []f64{len: current.len}
		for i, row in data {
			next[i] = current[i] * math.exp(-alpha * encoded[i] * stump_predict(stump, row))
		}
		current = normalized_weights(next) or {
			return err
		}
	}
	model.classes_ = prepared.classes
	model.n_features_in_ = prepared.features
	model.majority = prepared.majority
	model.learners = learners
	model.fitted = true
}

fn ensure_fitted(model &AdaBoostClassifier) ! {
	if !model.fitted || model.classes_.len != 2 {
		return errors.error('AdaBoostClassifier must be fitted before use', .efailed)
	}
}

fn check_fitted(model &AdaBoostClassifier, features int) ! {
	ensure_fitted(model) or {
		return err
	}
	if features != model.n_features_in_ {
		return errors.error('AdaBoost expected ${model.n_features_in_} features, got ${features}',
			.einval)
	}
}

// decision_function returns the signed ensemble score.
pub fn (model &AdaBoostClassifier) decision_function(x []f64) !f64 {
	check_fitted(model, x.len) or {
		return err
	}
	for value in x {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('AdaBoost prediction features must be finite', .einval)
		}
	}
	mut score := 0.0
	for learner in model.learners {
		score += learner.alpha * stump_predict(learner.stump, x)
	}
	if !finite_weight(score) {
		return errors.error('AdaBoost decision score is not finite', .efailed)
	}
	return score
}

// predict returns the class label with the higher ensemble vote.
pub fn (model &AdaBoostClassifier) predict(x []f64) !f64 {
	check_fitted(model, x.len) or {
		return err
	}
	if model.learners.len == 0 {
		// decision_function validates the features even when no stump was
		// strong enough to be recorded.
		model.decision_function(x) or {
			return err
		}
		return model.majority
	}
	score := model.decision_function(x) or {
		return err
	}
	return if score >= 0.0 { model.classes_[1] } else { model.classes_[0] }
}

// predict_proba returns [P(lower class), P(upper class)] for one sample.
pub fn (model &AdaBoostClassifier) predict_proba(x []f64) ![]f64 {
	score := model.decision_function(x) or {
		return err
	}
	probability := 1.0 / (1.0 + math.exp(-2.0 * score))
	return [1.0 - probability, probability]
}

// predict_many returns the predicted class label for every row, rejecting an
// unfitted model even when the batch is empty.
pub fn (model &AdaBoostClassifier) predict_many(data [][]f64) ![]f64 {
	ensure_fitted(model) or {
		return err
	}
	mut predictions := []f64{len: data.len}
	for i, row in data {
		predictions[i] = model.predict(row) or {
			return err
		}
	}
	return predictions
}
