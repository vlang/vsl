module fun

import math

// fresnel_c returns the Fresnel integral C(x) = integral_0^x cos(pi*t^2/2) dt.
pub fn fresnel_c(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 6.0 {
		return sign * fresnel_c_series(ax)
	}
	return sign * fresnel_c_asymptotic(ax)
}

// fresnel_s returns the Fresnel integral S(x) = integral_0^x sin(pi*t^2/2) dt.
pub fn fresnel_s(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 6.0 {
		return sign * fresnel_s_series(ax)
	}
	return sign * fresnel_s_asymptotic(ax)
}

fn fresnel_c_series(x f64) f64 {
	// C(x) = sum_{n=0}^\infty (-1)^n (pi/2)^(2n) x^(4n+1) / ((4n+1)(2n)!)
	// Use recurrence for terms to handle large x without factorial overflow.
	mut sum := x // n=0
	mut term := x
	for n := 1; n < 500; n++ {
		// term_n = term_{n-1} * ratio
		ratio := -(math.pi / 2.0) * (math.pi / 2.0) * math.pow(x, 4.0) *
			f64(4 * n - 3) / (f64(4 * n + 1) * f64(2 * n) * f64(2 * n - 1))
		term *= ratio
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && n > 10 {
			break
		}
	}
	return sum
}

fn fresnel_s_series(x f64) f64 {
	// S(x) = sum_{n=0}^\infty (-1)^n (pi/2)^(2n+1) x^(4n+3) / ((4n+3)(2n+1)!)
	mut sum := (math.pi / 2.0) * math.pow(x, 3.0) / 3.0 // n=0
	mut term := (math.pi / 2.0) * math.pow(x, 3.0) / 3.0
	for n := 1; n < 500; n++ {
		ratio := -(math.pi / 2.0) * (math.pi / 2.0) * math.pow(x, 4.0) *
			f64(4 * n - 1) / (f64(4 * n + 3) * f64(2 * n + 1) * f64(2 * n))
		term *= ratio
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && n > 10 {
			break
		}
	}
	return sum
}

fn fresnel_c_asymptotic(x f64) f64 {
	theta := math.pi * x * x / 2.0
	sint := math.sin(theta)
	cost := math.cos(theta)
	// f(x) and g(x) expansions
	u := 1.0 / (math.pi * math.pi * x * x * x * x)
	f := (1.0 / (math.pi * x)) * (1.0 - 3.0 * u + 105.0 * u * u)
	g := (1.0 / (math.pi * math.pi * x * x * x)) * (1.0 - 15.0 * u + 945.0 * u * u)
	return 0.5 + f * sint - g * cost
}

fn fresnel_s_asymptotic(x f64) f64 {
	theta := math.pi * x * x / 2.0
	sint := math.sin(theta)
	cost := math.cos(theta)
	u := 1.0 / (math.pi * math.pi * x * x * x * x)
	f := (1.0 / (math.pi * x)) * (1.0 - 3.0 * u + 105.0 * u * u)
	g := (1.0 / (math.pi * math.pi * x * x * x)) * (1.0 - 15.0 * u + 945.0 * u * u)
	return 0.5 - f * cost - g * sint
}
