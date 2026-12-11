module ml

import math

// GradientBoostingClassifierOptions configures binary logistic gradient
// boosting.
pub struct GradientBoostingClassifierOptions {
pub:
	n_estimators     int = 100
	learning_rate    f64 = 0.1
	max_depth        int = 3
	min_samples_leaf int = 1
	min_split_gain   f64 = 0.0
}

// GradientBoostingClassifier fits regression trees to the negative gradient of
// the binary logistic loss. Class labels may be any two finite values; the
// lower label maps to the negative class and the higher to the positive one.
pub struct GradientBoostingClassifier {
pub:
	n_estimators     int
	learning_rate    f64
	max_depth        int
	min_samples_leaf int
	min_split_gain   f64
pub mut:
	classes          []f64
	initial_log_odds f64
	trees            []&DecisionTreeRegressor
	fitted           bool
}

// new validates the boosting hyperparameters.
pub fn GradientBoostingClassifier.new(options GradientBoostingClassifierOptions) !&GradientBoostingClassifier {
	if options.n_estimators < 1 {
		return error('ml.GradientBoostingClassifier: n_estimators must be positive')
	}
	if math.is_nan(options.learning_rate) || math.is_inf(options.learning_rate, 0)
		|| options.learning_rate <= 0.0 || options.learning_rate > 1.0 {
		return error('ml.GradientBoostingClassifier: learning_rate must be in (0, 1]')
	}
	_ := DecisionTreeRegressor.new(options.max_depth, options.min_samples_leaf,
		options.min_split_gain)!
	return &GradientBoostingClassifier{
		n_estimators:     options.n_estimators
		learning_rate:    options.learning_rate
		max_depth:        options.max_depth
		min_samples_leaf: options.min_samples_leaf
		min_split_gain:   options.min_split_gain
	}
}

fn boosting_classifier_check_data(data [][]f64, target []f64) ! {
	if data.len == 0 {
		return error('ml.GradientBoostingClassifier: samples must not be empty')
	}
	if target.len != data.len {
		return error('ml.GradientBoostingClassifier: target length must match the sample count')
	}
	features := data[0].len
	if features == 0 {
		return error('ml.GradientBoostingClassifier: samples must have at least one feature')
	}
	for row in data {
		if row.len != features {
			return error('ml.GradientBoostingClassifier: all samples must have the same number of features')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.GradientBoostingClassifier: samples must contain only finite values')
			}
		}
	}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('ml.GradientBoostingClassifier: target must contain only finite values')
		}
	}
}

fn logistic_probability(value f64) f64 {
	if value >= 0.0 {
		return 1.0 / (1.0 + math.exp(-value))
	}
	exponential := math.exp(value)
	return exponential / (1.0 + exponential)
}

// fit trains the binary classifier on data and target.
pub fn (mut model GradientBoostingClassifier) fit(data [][]f64, target []f64) ! {
	boosting_classifier_check_data(data, target) or { return err }
	mut seen := map[f64]bool{}
	mut classes := []f64{}
	for value in target {
		canonical := if value == 0.0 { 0.0 } else { value }
		if !seen[canonical] {
			seen[canonical] = true
			classes << canonical
		}
	}
	classes.sort()
	if classes.len != 2 {
		return error('ml.GradientBoostingClassifier: target must contain exactly two classes')
	}
	model.classes = classes
	mut binary := []f64{len: target.len}
	mut positives := 0.0
	for index, value in target {
		if value == classes[1] {
			binary[index] = 1.0
			positives++
		}
	}
	probability := (positives + 0.5) / (f64(target.len) + 1.0)
	model.initial_log_odds = math.log(probability / (1.0 - probability))
	mut logits := []f64{len: data.len, init: model.initial_log_odds}
	model.trees = []&DecisionTreeRegressor{cap: model.n_estimators}
	for _ in 0 .. model.n_estimators {
		mut residuals := []f64{len: data.len}
		for index in 0 .. data.len {
			residuals[index] = binary[index] - logistic_probability(logits[index])
		}
		mut tree := DecisionTreeRegressor.new(model.max_depth, model.min_samples_leaf,
			model.min_split_gain)!
		tree.fit(data, residuals)!
		for index in 0 .. data.len {
			logits[index] += model.learning_rate * tree.predict(data[index])!
		}
		model.trees << tree
	}
	model.fitted = true
}

fn (model &GradientBoostingClassifier) logit(x []f64) !f64 {
	if !model.fitted {
		return error('ml.GradientBoostingClassifier: model is not fitted')
	}
	mut result := model.initial_log_odds
	for tree in model.trees {
		result += model.learning_rate * tree.predict(x)!
	}
	return result
}

// predict_proba returns the probability of the higher class label.
pub fn (model &GradientBoostingClassifier) predict_proba(x []f64) !f64 {
	return logistic_probability(model.logit(x)!)
}

// predict returns the most likely class label.
pub fn (model &GradientBoostingClassifier) predict(x []f64) !f64 {
	probability := model.predict_proba(x)!
	return if probability >= 0.5 { model.classes[1] } else { model.classes[0] }
}

// predict_many returns one label per sample.
pub fn (model &GradientBoostingClassifier) predict_many(data [][]f64) ![]f64 {
	if !model.fitted {
		return error('ml.GradientBoostingClassifier: model is not fitted')
	}
	mut result := []f64{len: data.len}
	for index, row in data {
		result[index] = model.predict(row)!
	}
	return result
}

// score returns the classification accuracy on data and target.
pub fn (model &GradientBoostingClassifier) score(data [][]f64, target []f64) !f64 {
	boosting_classifier_check_data(data, target) or { return err }
	predictions := model.predict_many(data)!
	mut correct := 0
	for index in 0 .. target.len {
		if predictions[index] == target[index] {
			correct++
		}
	}
	return f64(correct) / f64(target.len)
}
