module preprocessing

import math
import vsl.errors

// SubsetScoreFn scores a feature subset against the target. The scorer is
// supplied by the caller so cross-validation can be performed inside it; the
// selector itself never sees validation data during fitting.
pub type SubsetScoreFn = fn (data [][]f64, target []f64, features []int) !f64

// validate_selection_input reuses the shared matrix validation from
// selection.v and adds the sequential selectors' hyper-parameter checks.
fn validate_selection_input(data [][]f64, target []f64, k int, step int) !int {
	features := validate_correlation_matrix(data, target)!
	if k < 1 || step < 1 {
		return errors.error('selector k and step must be positive', .einval)
	}
	return features
}

// supported_names maps stored column indices back to caller-supplied names.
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

// selected_columns reuses the shared width/finite validation and projects the
// requested columns without changing row order.
fn selected_columns(data [][]f64, support []int, n_features int) ![][]f64 {
	if data.len == 0 {
		return [][]f64{}
	}
	validate_variance_matrix(data, n_features, true)!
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

// SequentialForwardSelector.new creates a forward selector that keeps k
// features, scored by the caller-supplied subset scorer.
pub fn SequentialForwardSelector.new(k int, score_fn SubsetScoreFn) &SequentialForwardSelector {
	return &SequentialForwardSelector{ k: k, score_fn: score_fn }
}

// fit greedily adds one feature at a time using only the training data.
// scores_ records the score at each step; support_ is kept in original column
// order so transform and get_feature_names_out are order-stable.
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
			if value > best_score || (best_feature >= 0 && value == best_score
				&& candidate < best_feature) {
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
	support.sort()
	selector.support_ = support
	selector.scores_ = scores
	selector.n_features_in_ = features
	selector.fitted = true
}

// transform projects data onto the fitted columns in original column order.
pub fn (selector &SequentialForwardSelector) transform(data [][]f64) ![][]f64 {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_,
		'SequentialForwardSelector') or {
		return err
	}
	return selected_columns(data, selector.support_, selector.n_features_in_)
}

// fit_transform fits the selector and returns the selected training columns.
pub fn (mut selector SequentialForwardSelector) fit_transform(data [][]f64, target []f64) ![][]f64 {
	selector.fit(data, target) or {
		return err
	}
	return selector.transform(data)
}

// get_support returns the selected column indices in original column order.
pub fn (selector &SequentialForwardSelector) get_support() ![]int {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_,
		'SequentialForwardSelector') or {
		return err
	}
	return selector.support_.clone()
}

// get_feature_names_out returns the selected names in original column order.
pub fn (selector &SequentialForwardSelector) get_feature_names_out(input_features []string) ![]string {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_,
		'SequentialForwardSelector') or {
		return err
	}
	return supported_names(selector.support_, input_features, selector.n_features_in_)
}

// RFE removes the weakest features in batches until k remain. Each round
// ranks the current features by leave-one-out subset score and removes the
// weakest min(step, active.len - k) of them at once. Ties favor the lowest
// feature index.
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

// RFE.new creates an eliminator that keeps k features, removing up to step
// features per round as scored by the caller-supplied subset scorer.
pub fn RFE.new(k int, step int, score_fn SubsetScoreFn) &RFE {
	return &RFE{ k: k, step: step, score_fn: score_fn }
}

// fit eliminates features round by round using only the training data.
// scores_ holds one leave-one-out score per removed feature (in removal
// order) followed by the final score of the retained subset.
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
		n_remove := if selector.step < active.len - selector.k {
			selector.step
		} else {
			active.len - selector.k
		}
		mut candidate_scores := []f64{len: active.len}
		for position in 0 .. active.len {
			mut trial := []int{}
			for i, feature in active {
				if i != position {
					trial << feature
				}
			}
			value := selector.score_fn(data, target, trial) or {
				return err
			}
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('selector scorer returned a non-finite value', .efailed)
			}
			candidate_scores[position] = value
		}
		mut ranked := []int{len: active.len, init: index}
		ranked.sort_with_compare(fn [candidate_scores, active] (a &int, b &int) int {
			if candidate_scores[*a] > candidate_scores[*b] {
				return -1
			}
			if candidate_scores[*a] < candidate_scores[*b] {
				return 1
			}
			return if active[*a] < active[*b] {
				-1
			} else if active[*a] > active[*b] {
				1
			} else {
				0
			}
		})
		// Sort positions before removing so index-based removal stays valid.
		mut removed := ranked[..n_remove].clone()
		removed.sort()
		mut remaining := []int{}
		for i, feature in active {
			if i in removed {
				continue
			}
			remaining << feature
		}
		for i in 0 .. n_remove {
			scores << candidate_scores[ranked[i]]
		}
		active = remaining.clone()
	}
	full_score := selector.score_fn(data, target, active) or {
		return err
	}
	if math.is_nan(full_score) || math.is_inf(full_score, 0) {
		return errors.error('RFE final score is not finite', .efailed)
	}
	scores << full_score
	selector.support_ = active
	selector.scores_ = scores
	selector.n_features_in_ = features
	selector.fitted = true
}

// transform projects data onto the fitted columns in original column order.
pub fn (selector &RFE) transform(data [][]f64) ![][]f64 {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_, 'RFE') or {
		return err
	}
	return selected_columns(data, selector.support_, selector.n_features_in_)
}

// fit_transform fits the eliminator and returns the selected training columns.
pub fn (mut selector RFE) fit_transform(data [][]f64, target []f64) ![][]f64 {
	selector.fit(data, target) or {
		return err
	}
	return selector.transform(data)
}

// get_support returns the retained column indices in original column order.
pub fn (selector &RFE) get_support() ![]int {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_, 'RFE') or {
		return err
	}
	return selector.support_.clone()
}

// get_feature_names_out returns the retained names in original column order.
pub fn (selector &RFE) get_feature_names_out(input_features []string) ![]string {
	validate_fitted_support(selector.fitted, selector.support_, selector.n_features_in_, 'RFE') or {
		return err
	}
	return supported_names(selector.support_, input_features, selector.n_features_in_)
}
