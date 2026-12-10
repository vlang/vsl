module deriv

import math
import vsl.errors

// GradientResult contains the estimated gradient and per-coordinate error
// estimates.
pub struct GradientResult {
pub:
	values         []f64
	error_estimate []f64
	evaluations    int
}

fn gradient_eval(f fn ([]f64) f64, point []f64) !f64 {
	value := f(point.clone())
	if !finite_deriv_value(value) {
		return errors.error('scalar function returned a non-finite value', .ebadfunc)
	}
	return value
}

fn gradient_point(x []f64, i int, delta f64) []f64 {
	mut point := x.clone()
	point[i] += delta
	return point
}

// gradient estimates the gradient of a scalar-valued function at x. h must be
// positive and finite; each coordinate uses h * max(1, abs(x[i])) as its initial
// step.
//
// Every coordinate uses the fourth-order five-point central stencil at s and
// s/2, refined with Richardson extrapolation; the difference between the two
// estimates supplies the per-coordinate error estimate. A non-positive or
// non-finite step, non-finite input or output, or an unrepresentable
// perturbation returns an error.
pub fn gradient(f fn ([]f64) f64, x []f64, h f64) !GradientResult {
	n := x.len
	if n == 0 || !finite_deriv_value(h) || h <= 0.0 {
		return errors.error('gradient requires non-empty input and a positive finite step',
			.einval)
	}

	mut steps := []f64{len: n}
	for i, coordinate in x {
		if !finite_deriv_value(coordinate) {
			return errors.error('gradient input coordinates must be finite', .einval)
		}
		step := h * math.max(1.0, math.abs(coordinate))
		half := step * 0.5
		if !finite_deriv_value(step) || step <= 0.0 || !finite_deriv_value(half) || half <= 0.0
			|| coordinate + 2.0 * step == coordinate || coordinate - 2.0 * step == coordinate
			|| coordinate + step == coordinate || coordinate - step == coordinate {
			return errors.error('gradient step is not representable at an input coordinate',
				.einval)
		}
		if !finite_deriv_value(2.0 * step) || !finite_deriv_value(2.0 * half) {
			return errors.error('gradient stencil offset is not finite', .einval)
		}
		steps[i] = step
	}

	mut values := []f64{len: n}
	mut error_estimate := []f64{len: n}
	mut evaluations := 0
	for i in 0 .. n {
		s := steps[i]
		mut estimates := [2]f64{}
		for level in 0 .. 2 {
			current := if level == 0 { s } else { s * 0.5 }
			p1 := gradient_eval(f, gradient_point(x, i, current)) or { return err }
			p2 := gradient_eval(f, gradient_point(x, i, 2.0 * current)) or { return err }
			m1 := gradient_eval(f, gradient_point(x, i, -current)) or { return err }
			m2 := gradient_eval(f, gradient_point(x, i, -2.0 * current)) or { return err }
			evaluations += 4
			denominator := 12.0 * current
			if !finite_deriv_value(denominator) || denominator == 0.0 {
				return errors.error('gradient stencil denominator is not finite', .einval)
			}
			// Divide each difference before scaling: 8 * (p1 - m1) can overflow
			// even when the derivative itself is representable.
			estimates[level] = (2.0 / 3.0) * (p1 - m1) / current - (p2 - m2) / denominator
		}
		// The five-point stencil has O(s^4) truncation error; Richardson
		// removes the leading term of the half-step estimate.
		value := estimates[1] + (estimates[1] - estimates[0]) / 15.0
		estimate := math.abs(estimates[1] - estimates[0]) / 15.0
		if !finite_deriv_value(value) || !finite_deriv_value(estimate) {
			return errors.error('gradient estimate is not finite', .ebadfunc)
		}
		values[i] = value
		error_estimate[i] = estimate
	}

	return GradientResult{
		values:         values
		error_estimate: error_estimate
		evaluations:    evaluations
	}
}
