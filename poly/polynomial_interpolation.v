module poly

import math

// PolynomialInterpolator interpolates tabulated data with the Lagrange
// polynomial through every knot, evaluated in barycentric form. Evaluation is
// stable for moderate knot counts; the exact integral is computed from the
// expanded monomial coefficients and can lose accuracy for many knots or wide
// ranges.
pub struct PolynomialInterpolator {
pub:
	x []f64
	y []f64
mut:
	weights []f64
}

// PolynomialInterpolator.new validates strictly increasing knots and computes
// the barycentric weights in log space so large knot counts do not overflow.
pub fn PolynomialInterpolator.new(x []f64, y []f64) !PolynomialInterpolator {
	check_knots(x, y)!
	weights := barycentric_weights(x)!
	return PolynomialInterpolator{
		x:       x.clone()
		y:       y.clone()
		weights: weights
	}
}

fn barycentric_weights(x []f64) ![]f64 {
	n := x.len
	mut log_weights := []f64{len: n}
	mut largest := -math.max_f64
	for i in 0 .. n {
		mut sum := 0.0
		for j in 0 .. n {
			if i != j {
				sum += math.log(math.abs(x[i] - x[j]))
			}
		}
		log_weights[i] = -sum
		if log_weights[i] > largest {
			largest = log_weights[i]
		}
	}
	mut weights := []f64{len: n}
	for i in 0 .. n {
		// x is strictly increasing, so exactly the n-1-i knots to the right
		// contribute a negative factor to the product.
		sign := if (n - 1 - i) % 2 == 0 { 1.0 } else { -1.0 }
		weights[i] = sign * math.exp(log_weights[i] - largest)
	}
	return weights
}

fn polynomial_check_query(x []f64, query f64) ! {
	if math.is_nan(query) {
		return error('poly interpolation: query must not be NaN')
	}
	if query < x[0] || query > x[x.len - 1] {
		return error('poly interpolation: query is outside the knot range')
	}
}

// eval returns the interpolating polynomial value at x. Extrapolation outside
// the knot range is rejected, matching the other interpolators.
pub fn (model &PolynomialInterpolator) eval(x f64) !f64 {
	polynomial_check_query(model.x, x) or { return err }
	for i, knot in model.x {
		if x == knot {
			return model.y[i]
		}
	}
	mut numerator := 0.0
	mut denominator := 0.0
	for i in 0 .. model.x.len {
		term := model.weights[i] / (x - model.x[i])
		numerator += term * model.y[i]
		denominator += term
	}
	if denominator == 0.0 {
		return error('poly interpolation: denominator vanished')
	}
	return numerator / denominator
}

// derivative returns the first derivative of the interpolating polynomial at x.
pub fn (model &PolynomialInterpolator) derivative(x f64) !f64 {
	polynomial_check_query(model.x, x) or { return err }
	for i, knot in model.x {
		if x == knot {
			mut total := 0.0
			for j in 0 .. model.x.len {
				if j != i {
					total += model.weights[j] / (model.weights[i] * (model.x[i] - model.x[j])) *
						(model.y[j] - model.y[i])
				}
			}
			return total
		}
	}
	value := model.eval(x)!
	mut numerator_derivative := 0.0
	mut denominator := 0.0
	mut denominator_derivative := 0.0
	for i in 0 .. model.x.len {
		delta := x - model.x[i]
		term := model.weights[i] / delta
		numerator_derivative -= term * model.y[i] / delta
		denominator_derivative -= term / delta
		denominator += term
	}
	if denominator == 0.0 {
		return error('poly interpolation: denominator vanished')
	}
	return (numerator_derivative - value * denominator_derivative) / denominator
}

fn (model &PolynomialInterpolator) monomial_coefficients() ![]f64 {
	n := model.x.len
	mut divided := model.y.clone()
	mut newton := []f64{len: n}
	newton[0] = divided[0]
	for order in 1 .. n {
		for i in 0 .. n - order {
			denominator := model.x[i + order] - model.x[i]
			if denominator == 0.0 {
				return error('poly interpolation: repeated knots')
			}
			divided[i] = (divided[i + 1] - divided[i]) / denominator
		}
		newton[order] = divided[0]
	}
	mut polynomial := [newton[n - 1]]
	for index := n - 2; index >= 0; index-- {
		polynomial = add(multiply(polynomial, [-model.x[index], 1.0]), [newton[index]])
	}
	for coefficient in polynomial {
		if math.is_nan(coefficient) || math.is_inf(coefficient, 0) {
			return error('poly interpolation: monomial coefficients are not finite')
		}
	}
	return polynomial
}

// integral returns the exact definite integral of the interpolating polynomial
// over [a, b]. Bounds may be reversed and must lie inside the knot range.
pub fn (model &PolynomialInterpolator) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	polynomial_check_query(model.x, a) or { return err }
	polynomial_check_query(model.x, b) or { return err }
	coefficients := model.monomial_coefficients()!
	mut total := 0.0
	for power, coefficient in coefficients {
		exponent := power + 1
		total += coefficient * (math.pow(b, f64(exponent)) - math.pow(a, f64(exponent))) /
			f64(exponent)
	}
	return total
}
