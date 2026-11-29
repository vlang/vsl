module ml

import math
import vsl.la

// PCA is a principal-component decomposition fitted with a symmetric Jacobi
// eigensolver on the sample covariance matrix. Components are ordered by
// descending explained variance and their signs are fixed deterministically.
pub struct PCA {
pub:
	n_components int
pub mut:
	mean                     []f64
	components               [][]f64
	explained_variance       []f64
	explained_variance_ratio []f64
	n_samples                int
	n_features               int
}

struct EigenPair {
	value f64
	index int
}

fn compare_eigen_pairs(a &EigenPair, b &EigenPair) int {
	if a.value > b.value {
		return -1
	}
	if a.value < b.value {
		return 1
	}
	return 0
}

fn pca_check_fit_data(data [][]f64) !int {
	if data.len < 2 {
		return error('ml.PCA: at least two samples are required')
	}
	return pca_check_projection_data(data)
}

fn pca_check_projection_data(data [][]f64) !int {
	if data.len == 0 {
		return error('ml.PCA: samples must not be empty')
	}
	features := data[0].len
	if features == 0 {
		return error('ml.PCA: samples must have at least one feature')
	}
	for row in data {
		if row.len != features {
			return error('ml.PCA: all samples must have the same number of features')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.PCA: samples must contain only finite values')
			}
		}
	}
	return features
}

// new_pca returns an unfitted estimator for the requested number of components.
pub fn new_pca(n_components int) !&PCA {
	if n_components < 1 {
		return error('ml.PCA: n_components must be positive')
	}
	return &PCA{ n_components: n_components }
}

// fit computes the mean, principal axes, and explained variances of data.
pub fn (mut model PCA) fit(data [][]f64) ! {
	features := pca_check_fit_data(data) or {
		return err
	}
	if model.n_components > features {
		return error('ml.PCA: n_components exceeds the number of features')
	}

	// Accumulate the mean in a scaled domain so finite inputs cannot overflow.
	mut mean := []f64{len: features}
	for j in 0 .. features {
		mut scale := 0.0
		for row in data {
			magnitude := math.abs(row[j])
			if magnitude > scale {
				scale = magnitude
			}
		}
		if scale == 0.0 {
			continue
		}
		mut scaled_sum := 0.0
		for row in data {
			scaled_sum += row[j] / scale
		}
		mean[j] = (scaled_sum / f64(data.len)) * scale
		if math.is_nan(mean[j]) || math.is_inf(mean[j], 0) {
			return error('ml.PCA: mean overflowed; samples must produce finite statistics')
		}
	}

	mut covariance := la.Matrix.new[f64](features, features)
	for i in 0 .. features {
		for j in i .. features {
			mut total := 0.0
			for row in data {
				total += (row[i] - mean[i]) * (row[j] - mean[j])
			}
			value := total / f64(data.len - 1)
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.PCA: covariance is not finite')
			}
			covariance.set(i, j, value)
			covariance.set(j, i, value)
		}
	}

	// Jacobi has an absolute tolerance floor, so normalize the covariance
	// before solving and rescale the eigenvalues afterwards. This keeps the
	// decomposition independent of the measurement scale.
	mut covariance_scale := 0.0
	for i in 0 .. features {
		for j in 0 .. features {
			magnitude := math.abs(covariance.get(i, j))
			if magnitude > covariance_scale {
				covariance_scale = magnitude
			}
		}
	}
	if covariance_scale > 0.0 {
		for i in 0 .. features {
			for j in 0 .. features {
				covariance.set(i, j, covariance.get(i, j) / covariance_scale)
			}
		}
	}

	mut eigenvectors := la.Matrix.new[f64](features, features)
	mut eigenvalues := []f64{len: features}
	la.jacobi(mut eigenvectors, mut eigenvalues, mut covariance) or {
		return err
	}
	for i in 0 .. features {
		eigenvalues[i] *= covariance_scale
		if math.is_nan(eigenvalues[i]) || math.is_inf(eigenvalues[i], 0) {
			return error('ml.PCA: eigenvalue is not finite')
		}
	}

	mut pairs := []EigenPair{len: features}
	for i in 0 .. features {
		pairs[i] = EigenPair{eigenvalues[i], i}
	}
	pairs.sort_with_compare(compare_eigen_pairs)

	mut total_variance := 0.0
	for pair in pairs {
		if pair.value > 0.0 {
			total_variance += pair.value
		}
	}
	mut components := [][]f64{len: model.n_components, init: []f64{len: features}}
	mut variance := []f64{len: model.n_components}
	mut ratio := []f64{len: model.n_components}
	for c in 0 .. model.n_components {
		pair := pairs[c]
		for j in 0 .. features {
			components[c][j] = eigenvectors.get(j, pair.index)
		}
		for j in 0 .. features {
			if math.abs(components[c][j]) > 1e-12 {
				if components[c][j] < 0.0 {
					for k in 0 .. features {
						components[c][k] = -components[c][k]
					}
				}
				break
			}
		}
		value := if pair.value > 0.0 { pair.value } else { 0.0 }
		variance[c] = value
		ratio[c] = if total_variance > 0.0 { value / total_variance } else { 0.0 }
	}

	model.mean = mean
	model.components = components
	model.explained_variance = variance
	model.explained_variance_ratio = ratio
	model.n_samples = data.len
	model.n_features = features
}

fn pca_check_fitted(model &PCA) ! {
	if model.components.len == 0 || model.components[0].len == 0 || model.mean.len == 0 {
		return error('ml.PCA: estimator is not fitted')
	}
}

// transform projects samples onto the retained principal components.
pub fn (model &PCA) transform(data [][]f64) ![][]f64 {
	pca_check_fitted(model) or {
		return err
	}
	features := pca_check_projection_data(data) or {
		return err
	}
	if features != model.n_features {
		return error('ml.PCA: sample feature count does not match the fitted model')
	}
	mut projected := [][]f64{len: data.len, init: []f64{len: model.n_components}}
	for i, row in data {
		for c, component in model.components {
			mut total := 0.0
			for j, value in row {
				total += (value - model.mean[j]) * component[j]
			}
			projected[i][c] = total
		}
	}
	return projected
}

// inverse_transform reconstructs samples from their component scores. When all
// components are retained this recovers the original centered data exactly.
pub fn (model &PCA) inverse_transform(projected [][]f64) ![][]f64 {
	pca_check_fitted(model) or {
		return err
	}
	if projected.len == 0 {
		return error('ml.PCA: projected samples must not be empty')
	}
	mut reconstructed := [][]f64{len: projected.len, init: []f64{len: model.n_features}}
	for i, scores in projected {
		if scores.len != model.n_components {
			return error('ml.PCA: projected score count does not match the fitted model')
		}
		for score in scores {
			if math.is_nan(score) || math.is_inf(score, 0) {
				return error('ml.PCA: component scores must be finite')
			}
		}
		for j in 0 .. model.n_features {
			mut total := model.mean[j]
			for c, component in model.components {
				total += scores[c] * component[j]
			}
			reconstructed[i][j] = total
		}
	}
	return reconstructed
}

// fit_transform fits the model and returns the projected training samples.
pub fn (mut model PCA) fit_transform(data [][]f64) ![][]f64 {
	model.fit(data) or {
		return err
	}
	return model.transform(data)
}
