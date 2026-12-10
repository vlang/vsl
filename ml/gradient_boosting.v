module ml

import math

// GradientBoostingOptions configures least-squares gradient boosting.
pub struct GradientBoostingOptions {
pub:
	n_estimators     int = 100
	learning_rate    f64 = 0.1
	max_depth        int = 3
	min_samples_leaf int = 1
	min_split_gain   f64 = 0.0
}

// GradientBoostingRegressor fits shallow regression trees to the residuals of
// the current ensemble. The initial prediction is the target mean, and each
// tree is scaled by the learning rate.
pub struct GradientBoostingRegressor {
pub:
	n_estimators     int
	learning_rate    f64
	max_depth        int
	min_samples_leaf int
	min_split_gain   f64
pub mut:
	initial_prediction f64
	trees              []&DecisionTreeRegressor
	fitted             bool
}

// new validates the boosting hyperparameters.
pub fn GradientBoostingRegressor.new(options GradientBoostingOptions) !&GradientBoostingRegressor {
	if options.n_estimators < 1 {
		return error('ml.GradientBoostingRegressor: n_estimators must be positive')
	}
	if math.is_nan(options.learning_rate) || math.is_inf(options.learning_rate, 0)
		|| options.learning_rate <= 0.0 || options.learning_rate > 1.0 {
		return error('ml.GradientBoostingRegressor: learning_rate must be in (0, 1]')
	}
	// Reject invalid tree parameters before any training work starts.
	_ := DecisionTreeRegressor.new(options.max_depth, options.min_samples_leaf,
		options.min_split_gain)!
	return &GradientBoostingRegressor{
		n_estimators:     options.n_estimators
		learning_rate:    options.learning_rate
		max_depth:        options.max_depth
		min_samples_leaf: options.min_samples_leaf
		min_split_gain:   options.min_split_gain
	}
}

fn boosting_check_data(data [][]f64, target []f64) ! {
	if data.len == 0 {
		return error('ml.GradientBoostingRegressor: samples must not be empty')
	}
	if target.len != data.len {
		return error('ml.GradientBoostingRegressor: target length must match the sample count')
	}
	features := data[0].len
	if features == 0 {
		return error('ml.GradientBoostingRegressor: samples must have at least one feature')
	}
	for row in data {
		if row.len != features {
			return error('ml.GradientBoostingRegressor: all samples must have the same number of features')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.GradientBoostingRegressor: samples must contain only finite values')
			}
		}
	}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('ml.GradientBoostingRegressor: target must contain only finite values')
		}
	}
}

// fit trains the ensemble on data and target.
pub fn (mut model GradientBoostingRegressor) fit(data [][]f64, target []f64) ! {
	boosting_check_data(data, target) or { return err }
	mut total := 0.0
	for value in target {
		total += value
	}
	model.initial_prediction = total / f64(target.len)
	mut predictions := []f64{len: data.len, init: model.initial_prediction}
	model.trees = []&DecisionTreeRegressor{cap: model.n_estimators}
	for _ in 0 .. model.n_estimators {
		mut residuals := []f64{len: data.len}
		for index in 0 .. data.len {
			residuals[index] = target[index] - predictions[index]
		}
		mut tree := DecisionTreeRegressor.new(model.max_depth, model.min_samples_leaf,
			model.min_split_gain)!
		tree.fit(data, residuals)!
		for index in 0 .. data.len {
			predictions[index] += model.learning_rate * tree.predict(data[index])!
		}
		model.trees << tree
	}
	model.fitted = true
}

// predict returns the boosted prediction for one sample.
pub fn (model &GradientBoostingRegressor) predict(x []f64) !f64 {
	if !model.fitted {
		return error('ml.GradientBoostingRegressor: model is not fitted')
	}
	mut result := model.initial_prediction
	for tree in model.trees {
		result += model.learning_rate * tree.predict(x)!
	}
	return result
}

// predict_many returns boosted predictions for every sample.
pub fn (model &GradientBoostingRegressor) predict_many(data [][]f64) ![]f64 {
	if !model.fitted {
		return error('ml.GradientBoostingRegressor: model is not fitted')
	}
	mut result := []f64{len: data.len}
	for index, row in data {
		result[index] = model.predict(row)!
	}
	return result
}

// score returns the coefficient of determination R^2 of the predictions.
pub fn (model &GradientBoostingRegressor) score(data [][]f64, target []f64) !f64 {
	boosting_check_data(data, target) or { return err }
	predictions := model.predict_many(data)!
	mut mean := 0.0
	for value in target {
		mean += value
	}
	mean /= f64(target.len)
	mut residual_sum := 0.0
	mut total_sum := 0.0
	for index in 0 .. target.len {
		residual := target[index] - predictions[index]
		residual_sum += residual * residual
		deviation := target[index] - mean
		total_sum += deviation * deviation
	}
	if total_sum == 0.0 {
		return if residual_sum == 0.0 { 1.0 } else { 0.0 }
	}
	return 1.0 - residual_sum / total_sum
}
