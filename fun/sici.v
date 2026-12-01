module fun

import math

const euler_gamma_const = 0.5772156649015328606

// si returns the sine integral Si(x) = integral_0^x sin(t)/t dt.
pub fn si(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return 0.0
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 8.0 {
		return sign * si_series(ax)
	}
	return sign * si_asymptotic(ax)
}

// ci returns the cosine integral Ci(x) = -integral_x^inf cos(t)/t dt (for x>0).
// For x<0, Ci(|x|) is returned (real part). Ci(0) = -inf.
pub fn ci(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	ax := math.abs(x)
	if ax == 0.0 {
		return math.inf(-1)
	}
	if ax <= 8.0 {
		return ci_series(ax)
	}
	return ci_asymptotic(ax)
}

fn si_series(x f64) f64 {
	// Si(x) = sum_{k=0}^\infty (-1)^k x^(2k+1) / ((2k+1)(2k+1)!)
	mut sum := 0.0
	mut term := x // k=0
	for k := 0; k < 200; k++ {
		sum += term
		// ratio to next
		// term_{k+1} = term_k * (-x^2) * (2k+1) / ((2k+3)(2k+2)(2k+3)?)
		// term_k = (-1)^k x^(2k+1)/((2k+1)(2k+1)!)
		// term_{k+1}/term_k = - x^2 * (2k+1) / ((2k+3) * (2k+2) * (2k+3)? no)
		// (2k+3)!/(2k+1)! = (2k+2)(2k+3); denominator (2k+3) vs (2k+1): ratio (2k+1)/(2k+3)
		// so ratio = - x^2 * (2k+1) / ((2k+2)(2k+3)(2k+3)? wait)
		// term_{k+1} = (-1)^{k+1} x^(2k+3)/((2k+3)(2k+3)!)
		// = term_k * [- x^2 * (2k+1) / ((2k+3) * (2k+2)(2k+3))]
		// = term_k * [- x^2 / ((2k+2)(2k+3))] * (2k+1)/(2k+3)? no let's just compute
		term = -term * x * x / (f64(2 * k + 2) * f64(2 * k + 3)) * f64(2 * k + 1) / f64(2 * k + 3)
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn ci_series(x f64) f64 {
	// Ci(x) = gamma + ln x + sum_{k=1}^\infty (-1)^k x^(2k)/(2k*(2k)!)
	mut sum := euler_gamma_const + math.log(x)
	for k := 1; k < 200; k++ {
		term := math.pow(-1.0, f64(k)) * math.pow(x, f64(2 * k)) / (f64(2 * k) * math.factorial(f64(2 * k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn si_asymptotic(x f64) f64 {
	// Si(x) ~ pi/2 - cos(x)/x*(1 - 2!/x^2 + 4!/x^4 - ...) - sin(x)/x^2*(1 - 3!/x^2 + 5!/x^4 - ...)
	cosx := math.cos(x)
	sinx := math.sin(x)
	inv := 1.0 / x
	u := inv * inv
	f := 1.0 - 2.0 * u + 24.0 * u * u - 720.0 * u * u * u
	g := 1.0 - 6.0 * u + 120.0 * u * u - 5040.0 * u * u * u
	return math.pi / 2.0 - cosx * inv * f - sinx * inv * inv * g
}

fn ci_asymptotic(x f64) f64 {
	// Ci(x) ~ sin(x)/x*(1 - 2!/x^2 + ...) - cos(x)/x^2*(1 - 3!/x^2 + ...)
	cosx := math.cos(x)
	sinx := math.sin(x)
	inv := 1.0 / x
	u := inv * inv
	f := 1.0 - 2.0 * u + 24.0 * u * u - 720.0 * u * u * u
	g := 1.0 - 6.0 * u + 120.0 * u * u - 5040.0 * u * u * u
	return sinx * inv * f - cosx * inv * inv * g
}
