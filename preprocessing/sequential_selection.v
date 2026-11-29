module preprocessing

import math
import vsl.errors

// SubsetScoreFn scores a feature subset against the target. The scorer is
// supplied by the caller so cross-validation can be performed inside it; the
// selector itself never sees validation data during fitting.
pub type SubsetScoreFn = fn (data [][]f64, target []f64, features []int) !f64

fn validate_selection_input(data [][]f64, target []f64, k int, step int) !int {
	if data.len == 0 || target.len != data.len {
		return errors.error('selector requires a non-empty matrix and a target per row', .einval)
	}
	if k < 1 || step < 1 {
		return errors.error('selector k and step must be positive', .einval)
	}
	features := data[0].len
	if features == 0 {
		return errors.error('selector requires at least one feature', .einval)
	}
	for row in data {
		if row.len != features {
			return errors.error('selector rows must have equal length', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('selector features must be finite', .einval)
			}
		}
	}
	for value in target {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('selector target must be finite', .einval)
		}
	}
	return features
}

fn validate_selected_model(fitted bool, support []int, n_features int) ! {
	if !fitted || support.len == 0 {
		return errors.error('selector must be fitted before use', .efailed)
	}
	if n_features == 0 {
		return errors.error('selector was fitted with no features', .efailed)
	}
}

fn supported_names(support []int, input_features []string, n_features int) ![]string {
	if input_features.len != n_features {
		return errors.error('feature name count does not match the fitted feature count', .einval)
	}
	mut names := []string{len: support.len}
	for i, index in support {
		names[i] = input_features[index]
	}
	return names
}

fn selected_columns(data [][]f64, support []int, n_features int) ![][]f64 {
	for row in data {
		if row.len != n_features {
			return errors.error('transform rows must match the fitted feature count', .einval)
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('transform features must be finite', .einval)
			}
		}
	}
	mut result := [][]f64{len: data.len, init: []f64{len: support.len}}
	for i, row in data {
		for j, feature in support {
			result[i][j] = row[feature]
		}
	}
	return result
}

// SequentialForwardSelector greedily adds the feature with the highest score
// until k features are selected. Ties are broken by the lowest feature index.
@[heap]
pub struct SequentialForwardSelector {
mut:
	fitted   bool
	support_ []int
pub:
	k        int
	score_fn SubsetScoreFn @[required]
pub mut:
	scores_        []f64
	n_features_in_ int
}

pub fn SequentialForwardSelector.new(k int, score_fn SubsetScoreFn) &SequentialForwardSelector {
	return &SequentialForwardSelector{ k: k, score_fn: score_fn }
}

pub fn (mut selector SequentialForwardSelector) fit(data [][]f64, target []f64) ! {
	features := validate_selection_input(data, target, selector.k, 1) or {
		return err
	}
	if selector.k > features {
		return errors.error('selector k exceeds the feature count', .einval)
	}
	if selector.score_fn == nil {
		return errors.error('selector requires a scoring function', .einval)
	}
	mut support := []int{}
	mut scores := []f64{len: selector.k}
	for step in 0 .. selector.k {
		mut best_score := -math.inf(1)
		mut best_feature := -1
		for candidate in 0 .. features {
			if candidate in support {
				continue
			}
			mut trial := support.clone()
			trial << candidate
			value := selector.score_fn(data, target, trial) or {
				return err
			}
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('selector scorer returned a non-finite value', .efailed)
			}
			if value > best_score || (value == best_score && candidate < best_feature) {
				best_score = value
				best_feature = candidate
			}
		}
		if best_feature < 0 {
			return errors.error('selector could not add another feature', .esanity)
		}
		support << best_feature
		scores[step] = best_score
	}
	selector.support_ = support
	selector.scores_ = scores
	selector.n_features_in_ = features
	selector.fitted = true
}

pub fn (selector &SequentialForwardSelector) transform(data [][]f64) ![][]f64 {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return selected_columns(data, selector.support_, selector.n_features_in_)
}

pub fn (mut selector SequentialForwardSelector) fit_transform(data [][]f64, target []f64) ![][]f64 {
	selector.fit(data, target) or {
		return err
	}
	return selector.transform(data)
}

pub fn (selector &SequentialForwardSelector) get_support() ![]int {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return selector.support_.clone()
}

pub fn (selector &SequentialForwardSelector) get_feature_names_out(input_features []string) ![]string {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return supported_names(selector.support_, input_features, selector.n_features_in_)
}

// RFE removes the weakest features in batches until k remain. Features are
// removed by lowest score, with the lowest index chosen on ties.
@[heap]
pub struct RFE {
mut:
	fitted   bool
	support_ []int
pub:
	k        int
	step     int = 1
	score_fn SubsetScoreFn @[required]
pub mut:
	scores_        []f64
	n_features_in_ int
}

pub fn RFE.new(k int, step int, score_fn SubsetScoreFn) &RFE {
	return &RFE{ k: k, step: step, score_fn: score_fn }
}

pub fn (mut selector RFE) fit(data [][]f64, target []f64) ! {
	features := validate_selection_input(data, target, selector.k, selector.step) or {
		return err
	}
	if selector.k > features {
		return errors.error('selector k exceeds the feature count', .einval)
	}
	if selector.score_fn == nil {
		return errors.error('selector requires a scoring function', .einval)
	}
	mut active := []int{len: features, init: 0}
	for i in 0 .. features {
		active[i] = i
	}
	mut scores := []f64{}
	for active.len > selector.k {
		mut best_score := -math.inf(1)
		mut best_position := -1
		for position in 0 .. active.len {
			mut trial := []int{}
			for i, feature in active {
				if i != position {
					trial << feature
				}
			}
			if trial.len == 0 {
				continue
			}
			value := selector.score_fn(data, target, trial) or {
				return err
			}
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('selector scorer returned a non-finite value', .efailed)
			}
			if value > best_score || (value == best_score && active[position] < active[best_position]) {
				best_score = value
				best_position = position
			}
		}
		if best_position < 0 {
			return errors.error('RFE could not remove another feature', .esanity)
		}
		mut remaining := []int{}
		for i, feature in active {
			if i == best_position {
				continue
			}
			remaining << feature
		}
		active = remaining.clone()
		scores << best_score
	}
	full_score := selector.score_fn(data, target, active) or {
		return err
	}
	scores << full_score
	selector.support_ = active
	selector.scores_ = scores
	selector.n_features_in_ = features
	selector.fitted = true
}

pub fn (selector &RFE) transform(data [][]f64) ![][]f64 {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return selected_columns(data, selector.support_, selector.n_features_in_)
}

pub fn (mut selector RFE) fit_transform(data [][]f64, target []f64) ![][]f64 {
	selector.fit(data, target) or {
		return err
	}
	return selector.transform(data)
}

pub fn (selector &RFE) get_support() ![]int {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return selector.support_.clone()
}

pub fn (selector &RFE) get_feature_names_out(input_features []string) ![]string {
	validate_selected_model(selector.fitted, selector.support_, selector.n_features_in_) or {
		return err
	}
	return supported_names(selector.support_, input_features, selector.n_features_in_)
}
