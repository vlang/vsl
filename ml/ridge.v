module ml

import math
import vsl.errors
import vsl.la
import vsl.lapack
import vsl.plot

// Ridge implements L2-regularized linear regression on top of `LinReg` and
// `ParamsReg[f64]`. It minimizes
// `0.5 * sum_i w_i * (y_i - intercept_ - x_i^T coef_)^2 + 0.5 * alpha * ||coef_||_2^2`
// with weighted feature and target centering so the intercept is unpenalized.
// When `alpha == 0.0` (or near-singular normal equations), thin SVD yields the
// minimum-norm least-squares solution without normal-equation conditioning loss.
@[heap]
pub struct Ridge {
mut:
	name   string
	data   &Data[f64] = unsafe { nil }
	fitted bool
pub mut:
	coef_      []f64
	intercept_ f64
	alpha      f64        = 1.0
	stat       &Stat[f64] = unsafe { nil }
	linreg     &LinReg    = unsafe { nil }
}

fn validate_ridge_inputs(data &Data[f64], alpha f64) ! {
	if math.is_nan(alpha) || math.is_inf(alpha, 0) || alpha < 0.0 {
		return errors.error('alpha must be finite and non-negative', .einval)
	}
	if data == unsafe { nil } || data.nb_samples <= 0 || data.x == unsafe { nil }
		|| data.x.m != data.nb_samples || data.x.n != data.nb_features
		|| data.y.len != data.nb_samples {
		return errors.error('training data dimensions do not match', .einval)
	}
}

// Ridge.new creates a new Ridge regression model. Panics if alpha is invalid.
pub fn Ridge.new(mut data Data[f64], name string, alpha f64) &Ridge {
	if math.is_nan(alpha) || math.is_inf(alpha, 0) || alpha < 0.0 {
		errors.vsl_panic('alpha must be finite and non-negative', .einval)
	}

	mut stat := Stat.from_data(mut data, 'stat_' + name)
	stat.update()

	mut linreg := LinReg.new(mut data, name + '_linreg')
	linreg.params.set_lambda(alpha)

	return &Ridge{
		name:   name
		data:   data
		alpha:  alpha
		stat:   stat
		linreg: linreg
		coef_:  []f64{len: data.nb_features}
	}
}

// Ridge.new_checked validates alpha and training data dimensions before
// creating a Ridge regression model.
pub fn Ridge.new_checked(mut data Data[f64], name string, alpha f64) !&Ridge {
	validate_ridge_inputs(data, alpha)!
	return Ridge.new(mut data, name, alpha)
}

// name returns the model name.
pub fn (o &Ridge) name() string {
	return o.name
}

// is_fitted reports whether the Ridge model has been trained successfully.
pub fn (o &Ridge) is_fitted() bool {
	return o.fitted
}

// predict returns the prediction for a feature vector.
pub fn (o &Ridge) predict(x []f64) f64 {
	if x.len != o.coef_.len {
		errors.vsl_panic('input dimension mismatch', .einval)
	}
	return o.linreg.predict(x)
}

// predict_checked validates that the model is fitted and the input vector has
// finite values matching the trained feature width before predicting.
pub fn (o &Ridge) predict_checked(x []f64) !f64 {
	if !o.fitted {
		return errors.error('ml.Ridge: model must be trained before predicting', .efailed)
	}
	if x.len != o.coef_.len {
		return errors.error('ml.Ridge: expected ${o.coef_.len} features, got ${x.len}',
			.einval)
	}
	for index, value in x {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return errors.error('ml.Ridge: prediction feature ${index} must be finite',
				.einval)
		}
	}
	prediction := o.intercept_ + la.vector_dot(x, o.coef_)
	if math.is_nan(prediction) || math.is_inf(prediction, 0) {
		return errors.error('ml.Ridge: prediction is not finite', .efailed)
	}
	return prediction
}

// train fits the Ridge model using weighted, centered SVD least squares.
pub fn (mut o Ridge) train() {
	o.train_with_sample_weights([]f64{}) or { errors.vsl_panic(err.msg(), .einval) }
}

// train_with_sample_weights fits the Ridge model using one finite,
// non-negative weight per sample. An empty slice assigns unit weight.
pub fn (mut o Ridge) train_with_sample_weights(sample_weights []f64) ! {
	validate_ridge_inputs(o.data, o.alpha)!
	m := o.data.nb_samples
	n := o.data.nb_features
	if sample_weights.len != 0 && sample_weights.len != m {
		return errors.error('sample_weights must be empty or match the number of samples',
			.einval)
	}

	mut weight_sum := 0.0
	mut active_count := 0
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
		active_count++
		if math.is_nan(o.data.y[i]) || math.is_inf(o.data.y[i], 0) {
			return errors.error('training targets must be finite', .einval)
		}
		y_sum += weight * o.data.y[i]
		if math.is_nan(y_sum) || math.is_inf(y_sum, 0) {
			return errors.error('weighted target sum overflowed', .einval)
		}
		for j in 0 .. n {
			value := o.data.x.get(i, j)
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('training features must be finite', .einval)
			}
			x_sums[j] += weight * value
			if math.is_nan(x_sums[j]) || math.is_inf(x_sums[j], 0) {
				return errors.error('weighted feature sum overflowed', .einval)
			}
		}
	}
	if weight_sum <= 0.0 || active_count == 0 {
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

	mut theta := []f64{len: n}
	if n > 0 && active_count > 1 {
		mut xw := []f64{len: active_count * n}
		mut yw := []f64{len: active_count}
		mut row := 0
		for i in 0 .. m {
			weight := if sample_weights.len == 0 { 1.0 } else { sample_weights[i] }
			if weight == 0.0 {
				continue
			}
			sqrt_w := math.sqrt(weight)
			yw_val := sqrt_w * (o.data.y[i] - y_mean)
			if math.is_nan(yw_val) || math.is_inf(yw_val, 0) {
				return errors.error('centered weighted target overflowed', .einval)
			}
			yw[row] = yw_val
			for j in 0 .. n {
				xw_val := sqrt_w * (o.data.x.get(i, j) - x_means[j])
				if math.is_nan(xw_val) || math.is_inf(xw_val, 0) {
					return errors.error('centered weighted feature overflowed', .einval)
				}
				xw[row * n + j] = xw_val
			}
			row++
		}

		k := if active_count < n { active_count } else { n }
		mut s := []f64{len: k}
		mut u := []f64{len: active_count * k}
		mut vt := []f64{len: k * n}
		mut info := lapack.dgesdd(.svd_store, active_count, n, mut xw, n, s, mut u, k, mut
			vt, n)
		$if !vsl_lapack_lapacke ? {
			if info > 0 {
				superb := []f64{len: k}
				info = lapack.dgesvd(.svd_store, .svd_store, active_count, n, mut xw,
					n, s, mut u, k, mut vt, n, superb)
			}
		}
		if info != 0 {
			return errors.error('ml.Ridge: SVD solver failed with info=${info}', .efailed)
		}

		max_s := if k > 0 { s[0] } else { 0.0 }
		sv_tol := f64(if active_count > n { active_count } else { n }) * 2.220446049250313e-16 * max_s
		for l in 0 .. k {
			sl := s[l]
			if o.alpha == 0.0 && sl <= sv_tol {
				continue
			}
			denom := sl * sl + o.alpha
			if denom <= 0.0 {
				continue
			}
			mut ut_y := 0.0
			for r in 0 .. active_count {
				ut_y += u[r * k + l] * yw[r]
			}
			scale := (sl / denom) * ut_y
			for j in 0 .. n {
				theta[j] += scale * vt[l * n + j]
			}
		}
	}

	mut intercept := y_mean
	for j in 0 .. n {
		if math.is_nan(theta[j]) || math.is_inf(theta[j], 0) {
			return errors.error('ml.Ridge: solved coefficient is not finite', .efailed)
		}
		intercept -= theta[j] * x_means[j]
	}
	if math.is_nan(intercept) || math.is_inf(intercept, 0) {
		return errors.error('ml.Ridge: solved intercept is not finite', .efailed)
	}

	o.linreg.params.set_lambda(o.alpha)
	o.linreg.params.set_params(theta, intercept)
	o.linreg.sample_weights = if sample_weights.len == 0 {
		[]f64{}
	} else {
		sample_weights.clone()
	}
	o.linreg.weight_sum = weight_sum
	o.linreg.fitted = true

	o.coef_ = theta
	o.intercept_ = intercept
	o.fitted = true
}

// get_plotter returns a plot for the model.
pub fn (o &Ridge) get_plotter() &plot.Plot {
	return o.linreg.get_plotter()
}
