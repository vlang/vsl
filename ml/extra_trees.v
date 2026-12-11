module ml

import math
import vsl.errors

// ExtraTreesOptions configures extremely randomized trees.
pub struct ExtraTreesOptions {
pub:
	n_estimators     int = 100
	max_depth        int = 8
	min_samples_leaf int = 1
	// max_features limits the features tried per split; zero means all.
	max_features int
	seed         u64 = 1
}

// ExtraTreesRegressor averages fully randomized regression trees. Each split
// samples a feature subset and a uniform threshold between that feature's
// observed minimum and maximum, keeping the best positive-variance gain. Every
// tree sees all samples (no bootstrap), and the seeded generator makes repeated
// fits deterministic.
pub struct ExtraTreesRegressor {
pub:
	options ExtraTreesOptions
pub mut:
	n_features_in_ int
	trees          []&RegressionNode
	fitted         bool
}

// new validates the ensemble hyperparameters.
pub fn ExtraTreesRegressor.new(options ExtraTreesOptions) !&ExtraTreesRegressor {
	if options.n_estimators < 1 {
		return errors.error('extra trees: n_estimators must be positive', .einval)
	}
	if options.max_depth < 0 {
		return errors.error('extra trees: max_depth must be non-negative', .einval)
	}
	if options.min_samples_leaf < 1 {
		return errors.error('extra trees: min_samples_leaf must be positive', .einval)
	}
	if options.max_features < 0 {
		return errors.error('extra trees: max_features must be non-negative', .einval)
	}
	return &ExtraTreesRegressor{
		options: options
	}
}

struct ExtraRandom {
mut:
	state u64
}

fn (mut random ExtraRandom) next() u64 {
	mut next := random.state
	next = next ^ (next << 13)
	next = next ^ (next >> 7)
	next = next ^ (next << 17)
	random.state = next
	return next
}

fn (mut random ExtraRandom) fraction() f64 {
	return f64(random.next() & u64(0x1fffffffffffff)) / 9007199254740992.0
}

fn extra_random_split(data [][]f64, target []f64, indices []int, min_leaf int, max_features int, mut random ExtraRandom) ?SplitCandidate {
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
	mut order := []int{len: features}
	for feature in 0 .. features {
		order[feature] = feature
	}
	// Partial Fisher-Yates shuffle of the feature order.
	for taken in 0 .. max_features {
		position := taken + int(random.fraction() * f64(features - taken))
		order[taken], order[position] = order[position], order[taken]
	}

	mut best := ?SplitCandidate(none)
	for taken in 0 .. max_features {
		feature := order[taken]
		mut smallest := data[indices[0]][feature]
		mut largest := smallest
		for index in indices {
			value := data[index][feature]
			if value < smallest {
				smallest = value
			}
			if value > largest {
				largest = value
			}
		}
		if largest <= smallest {
			continue
		}
		fraction := random.fraction()
		// Convex combination avoids overflowing `largest - smallest` on opposite-sign bounds.
		raw_threshold := smallest * (1.0 - fraction) + largest * fraction
		threshold := math.max(smallest, math.min(largest, raw_threshold))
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
		if left_count < min_leaf || right_count < min_leaf {
			continue
		}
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
	return best
}

fn build_extra_tree(data [][]f64, target []f64, indices []int, depth int, options ExtraTreesOptions, max_features int, mut random ExtraRandom) &RegressionNode {
	mut values := []f64{len: indices.len}
	for i, index in indices {
		values[i] = target[index]
	}
	mut node := &RegressionNode{
		value:   regression_mean(values)
		is_leaf: true
	}
	if depth >= options.max_depth {
		return node
	}
	split := extra_random_split(data, target, indices, options.min_samples_leaf,
		max_features, mut random) or {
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
	if left_indices.len < options.min_samples_leaf || right_indices.len < options.min_samples_leaf {
		return node
	}
	node.is_leaf = false
	node.feature = split.feature
	node.threshold = split.threshold
	node.left = build_extra_tree(data, target, left_indices, depth + 1, options, max_features,
		mut random)
	node.right = build_extra_tree(data, target, right_indices, depth + 1, options, max_features,
		mut random)
	return node
}

fn extra_trees_check_data(data [][]f64, target []f64) !int {
	if data.len == 0 || target.len != data.len {
		return errors.error('extra trees requires a non-empty matrix and a target per row',
			.einval)
	}
	features := data[0].len
	if features == 0 {
		return errors.error('extra trees requires at least one feature', .einval)
	}
	for row in data {
		if row.len != features {
			return errors.error('extra trees rows must have equal length', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('extra trees features must be finite', .einval)
			}
		}
	}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('extra trees target must be finite', .einval)
		}
	}
	return features
}

// fit grows the randomized ensemble.
pub fn (mut model ExtraTreesRegressor) fit(data [][]f64, target []f64) ! {
	features := extra_trees_check_data(data, target) or { return err }
	max_features := if model.options.max_features == 0 {
		features
	} else {
		if model.options.max_features > features {
			return errors.error('extra trees max_features exceeds the feature count', .einval)
		}
		model.options.max_features
	}
	mut indices := []int{len: data.len}
	for i in 0 .. data.len {
		indices[i] = i
	}
	mut random := ExtraRandom{
		state: if model.options.seed == 0 { u64(1) } else { model.options.seed }
	}
	mut trees := []&RegressionNode{cap: model.options.n_estimators}
	for _ in 0 .. model.options.n_estimators {
		trees << build_extra_tree(data, target, indices, 0, model.options, max_features,
			mut random)
	}
	model.trees = trees
	model.n_features_in_ = features
	model.fitted = true
}

fn extra_tree_predict(node &RegressionNode, x []f64) f64 {
	if node.is_leaf {
		return node.value
	}
	if x[node.feature] <= node.threshold {
		if child := node.left {
			return extra_tree_predict(child, x)
		}
	} else {
		if child := node.right {
			return extra_tree_predict(child, x)
		}
	}
	return node.value
}

// predict returns the mean tree prediction for one feature row.
pub fn (model &ExtraTreesRegressor) predict(x []f64) !f64 {
	if !model.fitted || model.trees.len == 0 {
		return errors.error('extra trees must be fitted before predict', .efailed)
	}
	if x.len != model.n_features_in_ {
		return errors.error('extra trees expected ${model.n_features_in_} features, got ${x.len}',
			.einval)
	}
	for value in x {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('prediction features must be finite', .einval)
		}
	}
	mut total := 0.0
	for tree in model.trees {
		total += extra_tree_predict(tree, x)
	}
	return total / f64(model.trees.len)
}

// predict_many returns one prediction per row.
pub fn (model &ExtraTreesRegressor) predict_many(data [][]f64) ![]f64 {
	if !model.fitted || model.trees.len == 0 {
		return errors.error('extra trees must be fitted before predict', .efailed)
	}
	mut predictions := []f64{len: data.len}
	for index, row in data {
		predictions[index] = model.predict(row)!
	}
	return predictions
}
