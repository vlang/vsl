module ml

import math
import vsl.errors

struct RegressionNode {
mut:
	feature   int
	threshold f64
	left      ?&RegressionNode
	right     ?&RegressionNode
	value     f64
	is_leaf   bool
}

// DecisionTreeRegressor is a CART regression tree with squared-error splits.
// Splits are deterministic: features and midpoint thresholds are scanned in
// ascending order, and ties keep the first candidate.
//
// This is the standalone `fit`/`predict` `!`-Result API for numeric matrices,
// matching KNNRegressor and LinReg. It is intentionally separate from the
// observer-based `DecisionTree` (which binds to `Data[f64]`, retrains on data
// changes and selects `CriterionType.mse` for regression) and from
// `RandomForest`, which ensembles observer `DecisionTree` instances. Sharing
// their node/splitting internals would couple two different ownership and
// error-handling models, so the two implementations stay separate.
@[heap]
pub struct DecisionTreeRegressor {
mut:
	root ?&RegressionNode
pub:
	max_depth        int = 8
	min_samples_leaf int = 1
	min_split_gain   f64 = 0.0
pub mut:
	n_features_in_ int
	fitted         bool
}

// DecisionTreeRegressor.new validates the tree limits and returns an unfitted
// regressor. max_depth must be non-negative, min_samples_leaf at least one,
// and min_split_gain finite and non-negative.
pub fn DecisionTreeRegressor.new(max_depth int, min_samples_leaf int, min_split_gain f64) !&DecisionTreeRegressor {
	if max_depth < 0 || min_samples_leaf < 1 {
		return errors.error('regression tree parameters must be non-negative', .einval)
	}
	if math.is_nan(min_split_gain) || math.is_inf(min_split_gain, 0) || min_split_gain < 0.0 {
		return errors.error('min_split_gain must be finite and non-negative', .einval)
	}
	return &DecisionTreeRegressor{
		max_depth:        max_depth
		min_samples_leaf: min_samples_leaf
		min_split_gain:   min_split_gain
	}
}

fn regression_mean(values []f64) f64 {
	mut total := 0.0
	for value in values {
		total += value
	}
	return total / f64(values.len)
}

struct SplitCandidate {
	feature   int
	threshold f64
	gain      f64
}

fn find_best_split(data [][]f64, target []f64, indices []int, min_leaf int) ?SplitCandidate {
	if indices.len < 2 * min_leaf {
		return none
	}
	mut mean := 0.0
	for index in indices {
		mean += target[index]
	}
	mean /= f64(indices.len)
	mut parent_variance := 0.0
	for index in indices {
		delta := target[index] - mean
		parent_variance += delta * delta
	}
	parent_variance /= f64(indices.len)
	if parent_variance <= 0.0 {
		return none
	}
	features := data[indices[0]].len
	mut best := ?SplitCandidate(none)
	for feature in 0 .. features {
		mut thresholds := []f64{}
		for index in indices {
			thresholds << data[index][feature]
		}
		thresholds.sort()
		mut previous := thresholds[0]
		for i in 1 .. thresholds.len {
			current := thresholds[i]
			if current == previous {
				continue
			}
			// Halve before adding so large finite values cannot overflow to +Inf.
			threshold := previous * 0.5 + current * 0.5
			mut left_count := 0
			mut right_count := 0
			mut left_sum := 0.0
			mut right_sum := 0.0
			for index in indices {
				if data[index][feature] <= threshold {
					left_count++
					left_sum += target[index]
				} else {
					right_count++
					right_sum += target[index]
				}
			}
			if left_count >= min_leaf && right_count >= min_leaf {
				left_mean := left_sum / f64(left_count)
				right_mean := right_sum / f64(right_count)
				mut child_error := 0.0
				for index in indices {
					expected := if data[index][feature] <= threshold {
						left_mean
					} else {
						right_mean
					}
					delta := target[index] - expected
					child_error += delta * delta
				}
				gain := parent_variance - child_error / f64(indices.len)
				if math.is_nan(gain) || math.is_inf(gain, 0) || gain <= 0.0 {
					continue
				}
				if candidate := best {
					if gain > candidate.gain {
						best = SplitCandidate{feature, threshold, gain}
					}
				} else {
					best = SplitCandidate{feature, threshold, gain}
				}
			}
			previous = current
		}
	}
	return best
}

fn build_regression_tree(data [][]f64, target []f64, indices []int, depth int, max_depth int, min_leaf int, min_gain f64) &RegressionNode {
	mut values := []f64{len: indices.len}
	for i, index in indices {
		values[i] = target[index]
	}
	mean := regression_mean(values)
	mut node := &RegressionNode{ value: mean, is_leaf: true }
	if depth >= max_depth {
		return node
	}
	split := find_best_split(data, target, indices, min_leaf) or {
		return node
	}
	if split.gain < min_gain {
		return node
	}
	mut left_indices := []int{}
	mut right_indices := []int{}
	for index in indices {
		if data[index][split.feature] <= split.threshold {
			left_indices << index
		} else {
			right_indices << index
		}
	}
	if left_indices.len < min_leaf || right_indices.len < min_leaf {
		return node
	}
	node.is_leaf = false
	node.feature = split.feature
	node.threshold = split.threshold
	node.left = build_regression_tree(data, target, left_indices, depth + 1, max_depth,
		min_leaf, min_gain)
	node.right = build_regression_tree(data, target, right_indices, depth + 1, max_depth,
		min_leaf, min_gain)
	return node
}

// fit builds the regression tree from a finite rectangular sample matrix.
pub fn (mut model DecisionTreeRegressor) fit(data [][]f64, target []f64) ! {
	if data.len == 0 || target.len != data.len {
		return errors.error('regression tree requires a non-empty matrix and a target per row',
			.einval)
	}
	features := data[0].len
	if features == 0 {
		return errors.error('regression tree requires at least one feature', .einval)
	}
	for row in data {
		if row.len != features {
			return errors.error('regression tree rows must have equal length', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('regression tree features must be finite', .einval)
			}
		}
	}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('regression tree target must be finite', .einval)
		}
	}
	mut indices := []int{len: data.len}
	for i in 0 .. data.len {
		indices[i] = i
	}
	model.root = build_regression_tree(data, target, indices, 0, model.max_depth,
		model.min_samples_leaf, model.min_split_gain)
	model.n_features_in_ = features
	model.fitted = true
}

// predict returns the leaf mean for one feature row.
pub fn (model &DecisionTreeRegressor) predict(x []f64) !f64 {
	if !model.fitted || model.root == none {
		return errors.error('regression tree must be fitted before predict', .efailed)
	}
	if x.len != model.n_features_in_ {
		return errors.error('regression tree expected ${model.n_features_in_} features, got ${x.len}',
			.einval)
	}
	for value in x {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('prediction features must be finite', .einval)
		}
	}
	mut node := model.root or {
		return errors.error('regression tree has no root', .esanity)
	}
	for !node.is_leaf {
		if x[node.feature] <= node.threshold {
			node = node.left or {
				return errors.error('regression tree has a missing left child', .esanity)
			}
		} else {
			node = node.right or {
				return errors.error('regression tree has a missing right child', .esanity)
			}
		}
	}
	return node.value
}

// predict_many returns one prediction per row, validating the fitted state
// before the batch so even an empty batch is rejected for an unfitted model.
pub fn (model &DecisionTreeRegressor) predict_many(data [][]f64) ![]f64 {
	if !model.fitted || model.root == none {
		return errors.error('regression tree must be fitted before predict', .efailed)
	}
	mut predictions := []f64{len: data.len}
	for i, row in data {
		predictions[i] = model.predict(row) or {
			return err
		}
	}
	return predictions
}
