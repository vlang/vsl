module ml

import math
import vsl.errors
import vsl.la
import vsl.plot
import vsl.util

// ElasticNet implements linear regression with combined L1 and L2
// regularization using coordinate descent on centered features and targets.
// For sample weights w_i (default 1.0) with sum W = sum(w_i), it minimizes
// `(1 / (2 * W)) * sum_i w_i * (y_i - intercept_ - x_i^T coef_)^2
//  + 0.5 * alpha * l1_ratio * ||coef_||_1
//  + 0.5 * alpha * (1 - l1_ratio) * ||coef_||_2^2`.
// When `l1_ratio == 1.0`, this matches `Lasso`; when `l1_ratio == 0.0`, it
// matches `Ridge` with penalty `alpha * W`.
@[heap]
pub struct ElasticNet {
mut:
	name   string
	data   &Data[f64] = unsafe { nil }
	fitted bool
pub mut:
	coef_      []f64
	intercept_ f64
	alpha      f64        = 1.0  // regularization strength
	l1_ratio   f64        = 0.5  // ratio of L1 vs L2 (1.0 = pure Lasso, 0.0 = pure Ridge)
	max_iter   int        = 1000 // maximum coordinate-descent passes
	tol        f64        = 1e-4 // convergence tolerance on max coordinate change
	stat       &Stat[f64] = unsafe { nil }
}

fn validate_elastic_net_hyperparams(alpha f64, l1_ratio f64, max_iter int, tol f64) ! {
	if math.is_nan(alpha) || math.is_inf(alpha, 0) || alpha < 0.0 {
		return errors.error('alpha must be finite and non-negative', .einval)
	}
	if math.is_nan(l1_ratio) || math.is_inf(l1_ratio, 0) || l1_ratio < 0.0 || l1_ratio > 1.0 {
		return errors.error('l1_ratio must be finite and between 0 and 1', .einval)
	}
	if max_iter <= 0 {
		return errors.error('max_iter must be positive', .einval)
	}
	if math.is_nan(tol) || math.is_inf(tol, 0) || tol < 0.0 {
		return errors.error('tol must be finite and non-negative', .einval)
	}
}

// ElasticNet.new creates a new ElasticNet regression model. Panics if alpha or
// l1_ratio is invalid.
pub fn ElasticNet.new(mut data Data[f64], name string, alpha f64, l1_ratio f64) &ElasticNet {
	if math.is_nan(alpha) || math.is_inf(alpha, 0) || alpha < 0.0 {
		errors.vsl_panic('alpha must be finite and non-negative', .einval)
	}
	if math.is_nan(l1_ratio) || math.is_inf(l1_ratio, 0) || l1_ratio < 0.0 || l1_ratio > 1.0 {
		errors.vsl_panic('l1_ratio must be finite and between 0 and 1', .einval)
	}

	mut stat := Stat.from_data(mut data, 'stat_' + name)
	stat.update()

	return &ElasticNet{
		name:     name
		data:     data
		alpha:    alpha
		l1_ratio: l1_ratio
		stat:     stat
		coef_:    []f64{len: data.nb_features}
	}
}

// ElasticNet.new_checked validates hyperparameters and training data dimensions
// before creating an ElasticNet regression model.
pub fn ElasticNet.new_checked(mut data Data[f64], name string, alpha f64, l1_ratio f64) !&ElasticNet {
	validate_elastic_net_hyperparams(alpha, l1_ratio, 1000, 1e-4)!
	if data == unsafe { nil } || data.nb_samples <= 0 || data.x == unsafe { nil }
		|| data.x.m != data.nb_samples || data.x.n != data.nb_features
		|| data.y.len != data.nb_samples {
		return errors.error('training data dimensions do not match', .einval)
	}
	return ElasticNet.new(mut data, name, alpha, l1_ratio)
}

// name returns the model name.
pub fn (o &ElasticNet) name() string {
	return o.name
}

// is_fitted reports whether the ElasticNet model has been trained successfully.
pub fn (o &ElasticNet) is_fitted() bool {
	return o.fitted
}

// predict returns the prediction for a feature vector.
pub fn (o &ElasticNet) predict(x []f64) f64 {
	if x.len != o.coef_.len {
		errors.vsl_panic('input dimension mismatch', .einval)
	}
	return o.intercept_ + la.vector_dot(x, o.coef_)
}

// predict_checked validates that the model is fitted and the input vector has
// finite values matching the trained feature width before predicting.
pub fn (o &ElasticNet) predict_checked(x []f64) !f64 {
	if !o.fitted {
		return errors.error('ml.ElasticNet: model must be trained before predicting', .efailed)
	}
	if x.len != o.coef_.len {
		return errors.error('ml.ElasticNet: expected ${o.coef_.len} features, got ${x.len}',
			.einval)
	}
	for index, value in x {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('ml.ElasticNet: prediction feature ${index} must be finite',
				.einval)
		}
	}
	prediction := o.intercept_ + la.vector_dot(x, o.coef_)
	if math.is_nan(prediction) || math.is_inf(prediction, 0) {
		return errors.error('ml.ElasticNet: prediction is not finite', .efailed)
	}
	return prediction
}

// train fits the ElasticNet model using coordinate descent.
pub fn (mut o ElasticNet) train() {
	o.train_with_sample_weights([]f64{}) or { errors.vsl_panic(err.msg(), .einval) }
}

// train_with_sample_weights fits the ElasticNet model using one finite,
// non-negative weight per sample. An empty slice assigns unit weight to each
// sample. Weights scale the data terms, and both L1 and L2 penalties scale
// with their sum so integer weights match fitting duplicated observations.
pub fn (mut o ElasticNet) train_with_sample_weights(sample_weights []f64) ! {
	if o.data == unsafe { nil } {
		return errors.error('training data must not be nil', .einval)
	}
	m := o.data.nb_samples
	n := o.data.nb_features
	x := o.data.x
	y := o.data.y
	if m <= 0 || x == unsafe { nil } || x.m != m || x.n != n || y.len != m {
		return errors.error('training data dimensions do not match', .einval)
	}
	if sample_weights.len != 0 && sample_weights.len != m {
		return errors.error('sample_weights must be empty or match the number of samples',
			.einval)
	}
	validate_elastic_net_hyperparams(o.alpha, o.l1_ratio, o.max_iter, o.tol)!

	mut weight_sum := 0.0
	mut y_sum := 0.0
	mut x_sums := []f64{len: n}
	for i in 0 .. m {
		weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
		if math.is_nan(weight) || math.is_inf(weight, 0) || weight < 0.0 {
			return errors.error('sample weights must be finite and non-negative', .einval)
		}
		weight_sum += weight
		if math.is_inf(weight_sum, 0) {
			return errors.error('sum of sample weights overflowed', .einval)
		}
		if weight == 0.0 {
			continue
		}
		if math.is_nan(y[i]) || math.is_inf(y[i], 0) {
			return errors.error('training targets must be finite', .einval)
		}
		y_sum += weight * y[i]
		if math.is_nan(y_sum) || math.is_inf(y_sum, 0) {
			return errors.error('weighted target sum overflowed', .einval)
		}
		for j in 0 .. n {
			value := x.get(i, j)
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('training features must be finite', .einval)
			}
			x_sums[j] += weight * value
			if math.is_nan(x_sums[j]) || math.is_inf(x_sums[j], 0) {
				return errors.error('weighted feature sum overflowed', .einval)
			}
		}
	}
	if weight_sum <= 0.0 {
		return errors.error('sample weights must have a positive sum', .einval)
	}

	y_mean := y_sum / weight_sum
	if math.is_nan(y_mean) || math.is_inf(y_mean, 0) {
		return errors.error('weighted target mean overflowed', .einval)
	}
	mut x_means := []f64{len: n}
	for j in 0 .. n {
		x_means[j] = x_sums[j] / weight_sum
		if math.is_nan(x_means[j]) || math.is_inf(x_means[j], 0) {
			return errors.error('weighted feature mean overflowed', .einval)
		}
	}

	mut x_norms := []f64{len: n}
	for j in 0 .. n {
		for i in 0 .. m {
			weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
			if weight == 0.0 {
				continue
			}
			centered := x.get(i, j) - x_means[j]
			x_norms[j] += weight * centered * centered
		}
		if math.is_nan(x_norms[j]) || math.is_inf(x_norms[j], 0) {
			return errors.error('weighted feature norm overflowed', .einval)
		}
	}

	mut coefficients := []f64{len: n}
	mut residual := y.clone()
	for i in 0 .. m {
		weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
		if weight == 0.0 {
			residual[i] = 0.0
			continue
		}
		residual[i] -= y_mean
		if math.is_nan(residual[i]) || math.is_inf(residual[i], 0) {
			return errors.error('centered targets overflowed', .einval)
		}
	}

	l1_penalty := o.alpha * o.l1_ratio * weight_sum / 2.0
	l2_penalty := o.alpha * (1.0 - o.l1_ratio) * weight_sum
	if math.is_nan(l1_penalty) || math.is_inf(l1_penalty, 0) || math.is_nan(l2_penalty)
		|| math.is_inf(l2_penalty, 0) {
		return errors.error('regularization penalty overflowed', .einval)
	}

	for _ in 0 .. o.max_iter {
		mut max_change := 0.0
		for j in 0 .. n {
			old_coef := coefficients[j]
			if old_coef != 0.0 {
				for i in 0 .. m {
					weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
					if weight == 0.0 {
						continue
					}
					centered := x.get(i, j) - x_means[j]
					residual[i] += centered * old_coef
					if math.is_nan(residual[i]) || math.is_inf(residual[i], 0) {
						return errors.error('coordinate residual overflowed', .einval)
					}
				}
			}

			mut rho := 0.0
			for i in 0 .. m {
				weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
				if weight == 0.0 {
					continue
				}
				centered := x.get(i, j) - x_means[j]
				rho += weight * centered * residual[i]
			}
			if math.is_nan(rho) || math.is_inf(rho, 0) {
				return errors.error('weighted feature-target product overflowed', .einval)
			}

			denom := x_norms[j] + l2_penalty
			mut new_coef := 0.0
			if denom > 0.0 {
				new_coef = soft_threshold(rho, l1_penalty) / denom
			}
			if math.is_nan(new_coef) || math.is_inf(new_coef, 0) {
				return errors.error('coefficient update overflowed', .einval)
			}
			coefficients[j] = new_coef
			if new_coef != 0.0 {
				for i in 0 .. m {
					weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
					if weight == 0.0 {
						continue
					}
					centered := x.get(i, j) - x_means[j]
					residual[i] -= centered * new_coef
					if math.is_nan(residual[i]) || math.is_inf(residual[i], 0) {
						return errors.error('coordinate residual overflowed', .einval)
					}
				}
			}

			change := math.abs(new_coef - old_coef)
			if change > max_change {
				max_change = change
			}
		}
		if max_change < o.tol || (o.tol == 0.0 && max_change == 0.0) {
			break
		}
	}

	mut intercept := y_mean
	for j in 0 .. n {
		intercept -= coefficients[j] * x_means[j]
	}
	if math.is_nan(intercept) || math.is_inf(intercept, 0) {
		return errors.error('intercept update overflowed', .einval)
	}
	o.coef_ = coefficients
	o.intercept_ = intercept
	o.fitted = true
}

// get_plotter returns a plot for the model.
pub fn (o &ElasticNet) get_plotter() &plot.Plot {
	min_x := o.stat.min_x[0]
	max_x := o.stat.max_x[0]
	x_values := util.lin_space(min_x, max_x, 100)
	y_values := x_values.map(o.predict([it]))

	mut plt := plot.Plot.new()
	plt.layout(title: 'ElasticNet Regression')
	plt.scatter(name: 'dataset', x: o.data.x.get_col(0), y: o.data.y, mode: 'markers')
	plt.scatter(name: 'prediction', x: x_values, y: y_values, mode: 'lines')

	return plt
}
