module ml

import math

// GaussianMixtureOptions configures expectation-maximization for a Gaussian
// mixture.
pub struct GaussianMixtureOptions {
pub:
	n_components int
	max_iter     int = 100
	tol          f64 = 1e-3
	reg_covar    f64 = 1e-6
	seed         u64 = 1
}

// GaussianMixture fits a mixture of full-covariance Gaussians with the
// expectation-maximization algorithm. The random initialization is seeded, so
// fitting the same data with the same options is deterministic.
pub struct GaussianMixture {
pub:
	n_components int
	max_iter     int
	tol          f64
	reg_covar    f64
	seed         u64
pub mut:
	// weights holds the mixing proportion of each component.
	weights []f64
	// means holds one mean vector per component.
	means [][]f64
	// covariances holds one full covariance matrix per component.
	covariances [][][]f64
	// n_iter is the number of EM iterations performed.
	n_iter int
	// converged reports whether the log-likelihood change fell below tol.
	converged bool
	// lower_bound is the total log-likelihood of the fitted model.
	lower_bound f64
	// n_samples and n_features record the fitted data shape.
	n_samples  int
	n_features int
}

// new returns an unfitted Gaussian mixture estimator.
pub fn GaussianMixture.new(options GaussianMixtureOptions) !&GaussianMixture {
	if options.n_components < 1 {
		return error('ml.GaussianMixture: n_components must be positive')
	}
	if options.max_iter < 1 {
		return error('ml.GaussianMixture: max_iter must be positive')
	}
	if math.is_nan(options.tol) || math.is_inf(options.tol, 0) || options.tol <= 0.0 {
		return error('ml.GaussianMixture: tol must be positive and finite')
	}
	if math.is_nan(options.reg_covar) || math.is_inf(options.reg_covar, 0)
		|| options.reg_covar < 0.0 {
		return error('ml.GaussianMixture: reg_covar must be non-negative and finite')
	}
	return &GaussianMixture{
		n_components: options.n_components
		max_iter:     options.max_iter
		tol:          options.tol
		reg_covar:    options.reg_covar
		seed:         options.seed
	}
}

fn gmm_check_data(data [][]f64) !int {
	if data.len == 0 {
		return error('ml.GaussianMixture: samples must not be empty')
	}
	features := data[0].len
	if features == 0 {
		return error('ml.GaussianMixture: samples must have at least one feature')
	}
	for row in data {
		if row.len != features {
			return error('ml.GaussianMixture: all samples must have the same number of features')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.GaussianMixture: samples must contain only finite values')
			}
		}
	}
	return features
}

fn gmm_cholesky(covariance [][]f64, dimension int) ![][]f64 {
	mut lower := [][]f64{len: dimension, init: []f64{len: dimension}}
	for row in 0 .. dimension {
		for column in 0 .. row + 1 {
			mut sum := covariance[row][column]
			for k in 0 .. column {
				sum -= lower[row][k] * lower[column][k]
			}
			if row == column {
				if sum <= 0.0 || math.is_nan(sum) {
					return error('ml.GaussianMixture: covariance is not positive definite')
				}
				lower[row][column] = math.sqrt(sum)
			} else {
				lower[row][column] = sum / lower[column][column]
			}
		}
	}
	return lower
}

fn gmm_half_log_det(lower [][]f64, dimension int) f64 {
	mut result := 0.0
	for index in 0 .. dimension {
		result += math.log(lower[index][index])
	}
	return result
}

fn gmm_mahalanobis(lower [][]f64, dimension int, difference []f64) f64 {
	// Solve L * z = difference, then return |z|^2.
	mut z := []f64{len: dimension}
	for row in 0 .. dimension {
		mut sum := difference[row]
		for k in 0 .. row {
			sum -= lower[row][k] * z[k]
		}
		z[row] = sum / lower[row][row]
	}
	mut result := 0.0
	for value in z {
		result += value * value
	}
	return result
}

fn gmm_log_sum_exp(values []f64) f64 {
	mut largest := values[0]
	for value in values {
		if value > largest {
			largest = value
		}
	}
	if math.is_inf(largest, -1) {
		return math.inf(-1)
	}
	mut sum := 0.0
	for value in values {
		if math.is_inf(value, -1) {
			continue
		}
		sum += math.exp(value - largest)
	}
	return largest + math.log(sum)
}

fn gmm_component_log_norm(weight f64, dimension int, lower [][]f64) f64 {
	if weight <= 0.0 {
		return math.inf(-1)
	}
	return math.log(weight) - 0.5 * f64(dimension) * math.log(2.0 * math.pi) -
		gmm_half_log_det(lower, dimension)
}

// fit runs the EM algorithm on data with full-covariance components.
pub fn (mut model GaussianMixture) fit(data [][]f64) ! {
	dimension := gmm_check_data(data) or { return err }
	samples := data.len
	components := model.n_components
	if components > samples {
		return error('ml.GaussianMixture: n_components must not exceed the sample count')
	}

	mut state := if model.seed == 0 { u64(1) } else { model.seed }
	mut chosen := []int{}
	// K-means++ seeding spreads the initial means instead of risking several
	// of them inside one dense group.
	mut min_distances := []f64{len: samples, init: math.max_f64}
	next_state, random := kmeans_next_random(state)
	state = next_state
	chosen << int(random % u64(samples))
	for component in 1 .. components {
		last := chosen[component - 1]
		mut distance_sum := 0.0
		for sample in 0 .. samples {
			mut distance := 0.0
			for feature in 0 .. dimension {
				delta := data[sample][feature] - data[last][feature]
				distance += delta * delta
			}
			if distance < min_distances[sample] {
				min_distances[sample] = distance
			}
			distance_sum += min_distances[sample]
		}
		mut selected := 0
		weighted_state, weighted_random := kmeans_next_random(state)
		state = weighted_state
		if distance_sum == 0.0 {
			selected = int(weighted_random % u64(samples))
		} else {
			threshold := f64(weighted_random & u64(0x1fffffffffffff)) / 9007199254740992.0 *
				distance_sum
			mut cumulative := 0.0
			selected = samples - 1
			for sample, distance in min_distances {
				cumulative += distance
				if cumulative > threshold {
					selected = sample
					break
				}
			}
		}
		chosen << selected
	}

	mut global_mean := []f64{len: dimension}
	for row in data {
		for feature in 0 .. dimension {
			global_mean[feature] += row[feature]
		}
	}
	for feature in 0 .. dimension {
		global_mean[feature] /= f64(samples)
	}
	mut global_covariance := [][]f64{len: dimension, init: []f64{len: dimension}}
	for row in data {
		for a in 0 .. dimension {
			for b in 0 .. dimension {
				global_covariance[a][b] += (row[a] - global_mean[a]) * (row[b] - global_mean[b])
			}
		}
	}
	for a in 0 .. dimension {
		for b in 0 .. dimension {
			global_covariance[a][b] /= f64(samples)
		}
	}

	mut assignments := []int{len: samples}
	mut initial_counts := []f64{len: components}
	mut means := [][]f64{len: components, init: []f64{len: dimension}}
	for sample in 0 .. samples {
		mut best := 0
		mut best_distance := math.max_f64
		for component in 0 .. components {
			mut distance := 0.0
			for feature in 0 .. dimension {
				delta := data[sample][feature] - data[chosen[component]][feature]
				distance += delta * delta
			}
			if distance < best_distance {
				best = component
				best_distance = distance
			}
		}
		assignments[sample] = best
		initial_counts[best]++
		for feature in 0 .. dimension {
			means[best][feature] += data[sample][feature]
		}
	}
	for component in 0 .. components {
		if initial_counts[component] > 0.0 {
			for feature in 0 .. dimension {
				means[component][feature] /= initial_counts[component]
			}
		} else {
			means[component] = data[chosen[component]].clone()
		}
	}
	model.weights = []f64{len: components}
	model.means = means
	model.covariances = [][][]f64{len: components}
	for component in 0 .. components {
		mut covariance := [][]f64{len: dimension, init: []f64{len: dimension}}
		if initial_counts[component] > 1.0 {
			for sample in 0 .. samples {
				if assignments[sample] != component {
					continue
				}
				for a in 0 .. dimension {
					delta_a := data[sample][a] - means[component][a]
					for b in 0 .. dimension {
						covariance[a][b] += delta_a * (data[sample][b] - means[component][b])
					}
				}
			}
			for a in 0 .. dimension {
				for b in 0 .. dimension {
					covariance[a][b] /= initial_counts[component]
				}
			}
		} else {
			covariance = global_covariance.map(it.clone())
		}
		for index in 0 .. dimension {
			covariance[index][index] += model.reg_covar
		}
		model.covariances[component] = covariance
		model.weights[component] = if initial_counts[component] > 0.0 {
			initial_counts[component] / f64(samples)
		} else {
			1.0 / f64(components)
		}
	}
	model.n_samples = samples
	model.n_features = dimension
	model.converged = false
	model.n_iter = 0

	mut previous := -math.max_f64
	mut log_probabilities := [][]f64{len: samples, init: []f64{len: components}}
	for iteration in 0 .. model.max_iter {
		mut lower_triangles := [][][]f64{len: components}
		mut log_normalization := []f64{len: components}
		for component in 0 .. components {
			lower := gmm_cholesky(model.covariances[component], dimension) or { return err }
			lower_triangles[component] = lower
			log_normalization[component] = gmm_component_log_norm(model.weights[component],
				dimension, lower)
		}

		// E step: normalized responsibilities replace the raw log probabilities.
		mut total := 0.0
		mut differences := []f64{len: dimension}
		for sample in 0 .. samples {
			mut row := []f64{len: components}
			for component in 0 .. components {
				for feature in 0 .. dimension {
					differences[feature] = data[sample][feature] - model.means[component][feature]
				}
				mahalanobis := gmm_mahalanobis(lower_triangles[component], dimension,
					differences)
				row[component] = log_normalization[component] - 0.5 * mahalanobis
			}
			normalizer := gmm_log_sum_exp(row)
			total += normalizer
			for component in 0 .. components {
				if math.is_inf(row[component], -1) {
					log_probabilities[sample][component] = 0.0
				} else if math.is_inf(normalizer, -1) {
					log_probabilities[sample][component] = 1.0 / f64(components)
				} else {
					log_probabilities[sample][component] = math.exp(row[component] - normalizer)
				}
			}
		}
		model.lower_bound = total
		model.n_iter = iteration + 1
		if math.abs(total - previous) < model.tol {
			model.converged = true
			break
		}
		previous = total

		// M step.
		mut counts := []f64{len: components}
		for component in 0 .. components {
			mut mean := []f64{len: dimension}
			for sample in 0 .. samples {
				responsibility := log_probabilities[sample][component]
				counts[component] += responsibility
				for feature in 0 .. dimension {
					mean[feature] += responsibility * data[sample][feature]
				}
			}
			if counts[component] > 0.0 {
				for feature in 0 .. dimension {
					mean[feature] /= counts[component]
				}
				model.means[component] = mean
			}
		}
		mut weight_total := 0.0
		for component in 0 .. components {
			model.weights[component] = counts[component] / f64(samples)
			weight_total += model.weights[component]
		}
		if weight_total <= 0.0 {
			for component in 0 .. components {
				model.weights[component] = 1.0 / f64(components)
			}
		} else {
			for component in 0 .. components {
				model.weights[component] /= weight_total
			}
		}
		for component in 0 .. components {
			if counts[component] <= 0.0 {
				continue
			}
			mut covariance := [][]f64{len: dimension, init: []f64{len: dimension}}
			for sample in 0 .. samples {
				responsibility := log_probabilities[sample][component]
				for a in 0 .. dimension {
					delta_a := data[sample][a] - model.means[component][a]
					for b in 0 .. dimension {
						covariance[a][b] += responsibility * delta_a * (data[sample][b] -
							model.means[component][b])
					}
				}
			}
			for a in 0 .. dimension {
				for b in 0 .. dimension {
					covariance[a][b] /= counts[component]
				}
				covariance[a][a] += model.reg_covar
			}
			model.covariances[component] = covariance
		}
	}
}

fn gmm_check_fitted(model &GaussianMixture) ! {
	if model.means.len == 0 {
		return error('ml.GaussianMixture: model is not fitted')
	}
}

// predict_proba returns the posterior probability of each component for every
// sample.
pub fn (model &GaussianMixture) predict_proba(data [][]f64) ![][]f64 {
	gmm_check_fitted(model) or { return err }
	dimension := gmm_check_data(data) or { return err }
	if dimension != model.n_features {
		return error('ml.GaussianMixture: feature count does not match the fitted model')
	}
	mut lower_triangles := [][][]f64{len: model.n_components}
	mut log_normalization := []f64{len: model.n_components}
	for component in 0 .. model.n_components {
		lower := gmm_cholesky(model.covariances[component], dimension) or { return err }
		lower_triangles[component] = lower
		log_normalization[component] = gmm_component_log_norm(model.weights[component],
			dimension, lower)
	}
	mut result := [][]f64{len: data.len}
	mut differences := []f64{len: dimension}
	for sample, row in data {
		mut scores := []f64{len: model.n_components}
		for component in 0 .. model.n_components {
			for feature in 0 .. dimension {
				differences[feature] = row[feature] - model.means[component][feature]
			}
			scores[component] = log_normalization[component] - 0.5 * gmm_mahalanobis(lower_triangles[component],
				dimension, differences)
		}
		normalizer := gmm_log_sum_exp(scores)
		mut probabilities := []f64{len: model.n_components}
		for component in 0 .. model.n_components {
			if math.is_inf(scores[component], -1) {
				probabilities[component] = 0.0
			} else if math.is_inf(normalizer, -1) {
				probabilities[component] = 1.0 / f64(model.n_components)
			} else {
				probabilities[component] = math.exp(scores[component] - normalizer)
			}
		}
		result[sample] = probabilities
	}
	return result
}

// predict returns the most likely component index for every sample.
pub fn (model &GaussianMixture) predict(data [][]f64) ![]int {
	probabilities := model.predict_proba(data)!
	mut labels := []int{len: probabilities.len}
	for sample, row in probabilities {
		mut best := 0
		for component in 1 .. row.len {
			if row[component] > row[best] {
				best = component
			}
		}
		labels[sample] = best
	}
	return labels
}

// score returns the mean log-likelihood of data under the fitted model.
pub fn (model &GaussianMixture) score(data [][]f64) !f64 {
	gmm_check_fitted(model) or { return err }
	dimension := gmm_check_data(data) or { return err }
	if dimension != model.n_features {
		return error('ml.GaussianMixture: feature count does not match the fitted model')
	}
	mut lower_triangles := [][][]f64{len: model.n_components}
	mut log_normalization := []f64{len: model.n_components}
	for component in 0 .. model.n_components {
		lower := gmm_cholesky(model.covariances[component], dimension) or { return err }
		lower_triangles[component] = lower
		log_normalization[component] = gmm_component_log_norm(model.weights[component],
			dimension, lower)
	}
	mut total := 0.0
	mut differences := []f64{len: dimension}
	for row in data {
		mut scores := []f64{len: model.n_components}
		for component in 0 .. model.n_components {
			for feature in 0 .. dimension {
				differences[feature] = row[feature] - model.means[component][feature]
			}
			scores[component] = log_normalization[component] - 0.5 * gmm_mahalanobis(lower_triangles[component],
				dimension, differences)
		}
		total += gmm_log_sum_exp(scores)
	}
	return total / f64(data.len)
}

fn gmm_parameter_count(model &GaussianMixture) int {
	dimension := model.n_features
	components := model.n_components
	return components * (dimension + dimension * (dimension + 1) / 2) + components - 1
}

// bic returns the Bayesian information criterion of the fitted model.
pub fn (model &GaussianMixture) bic() !f64 {
	gmm_check_fitted(model) or { return err }
	return -2.0 * model.lower_bound + f64(gmm_parameter_count(model)) * math.log(f64(model.n_samples))
}

// aic returns the Akaike information criterion of the fitted model.
pub fn (model &GaussianMixture) aic() !f64 {
	gmm_check_fitted(model) or { return err }
	return -2.0 * model.lower_bound + 2.0 * f64(gmm_parameter_count(model))
}
