module deriv

import math
import vsl.errors
import vsl.func

fn second_derivative_estimate(f func.Fn, x f64, h f64) !f64 {
	f0 := f.safe_eval(x) or { return err }
	fp := f.safe_eval(x + h) or { return err }
	fm := f.safe_eval(x - h) or { return err }
	// Difference against the baseline first: 2 * f(x) can overflow for a large
	// finite offset even when the centered second difference is finite.
	return ((fp - f0) + (fm - f0)) / (h * h)
}

// second_derivative estimates the second derivative of f at x and returns the
// value with an absolute error estimate. The centered second difference is
// evaluated at h and h/2, then refined with Richardson extrapolation, which
// removes the leading O(h^2) truncation term. h must be positive and finite.
//
// The function value at every stencil point must be finite; a NaN or infinite
// value, an unrepresentable perturbation, or a non-finite estimate returns an
// error.
pub fn second_derivative(f func.Fn, x f64, h f64) !(f64, f64) {
	if !finite_deriv_value(h) || h <= 0.0 {
		return errors.error('second derivative requires a positive finite step', .einval)
	}
	half := h * 0.5
	if !finite_deriv_value(half) || half <= 0.0 || x + h == x || x - h == x || x + half == x
		|| x - half == x {
		return errors.error('second derivative step is not representable at x', .einval)
	}
	large := second_derivative_estimate(f, x, h)!
	small := second_derivative_estimate(f, x, half)!
	// Add the correction to the fine estimate instead of scaling the fine
	// value up first: 4 * small can overflow for a large finite result.
	value := small + (small - large) / 3.0
	estimate := math.abs(small - large) / 3.0
	if !finite_deriv_value(value) || !finite_deriv_value(estimate) {
		return errors.error('second derivative estimate is not finite', .ebadfunc)
	}
	return value, estimate
}
