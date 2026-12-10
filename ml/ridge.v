module ml

import math
import vsl.errors
import vsl.la
import vsl.plot

// Ridge implements L2-regularized linear regression on top of `LinReg` and
// `ParamsReg[f64]`. It minimizes
// `0.5 * sum_i w_i * (y_i - intercept_ - x_i^T coef_)^2 + 0.5 * alpha * ||coef_||_2^2`
// with weighted feature and target centering so the intercept is unpenalized.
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

// train fits the Ridge model using the centered closed-form normal equations.
pub fn (mut o Ridge) train() {
	o.train_with_sample_weights([]f64{}) or { errors.vsl_panic(err.msg(), .einval) }
}

// train_with_sample_weights fits the Ridge model using one finite,
// non-negative weight per sample. An empty slice assigns unit weight.
pub fn (mut o Ridge) train_with_sample_weights(sample_weights []f64) ! {
	validate_ridge_inputs(o.data, o.alpha)!
	o.linreg.params.set_lambda(o.alpha)
	o.linreg.train_with_sample_weights(sample_weights)!
	o.coef_ = o.linreg.params.access_thetas().clone()
	o.intercept_ = o.linreg.params.get_bias()
	o.fitted = true
}

// get_plotter returns a plot for the model.
pub fn (o &Ridge) get_plotter() &plot.Plot {
	return o.linreg.get_plotter()
}
