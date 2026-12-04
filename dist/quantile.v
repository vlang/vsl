module dist

import math

// normal_quantile returns the inverse standard-normal CDF (probit): the
// value x such that P(Z <= x) = p for Z ~ N(0,1). p must lie in (0, 1);
// otherwise NaN is returned. Uses Acklam's rational approximation followed
// by one Newton refinement against the normal CDF.
pub fn normal_quantile(p f64) f64 {
	if math.is_nan(p) || p <= 0.0 || p >= 1.0 {
		return math.nan()
	}
	if p == 0.5 {
		return 0.0
	}
	mut x := acklam(p)
	// One Newton refinement using the standard normal density and CDF.
	den := 0.5 * math.erfc(-x / math.sqrt(2.0))
	err := den - p
	if err == 0.0 {
		return x
	}
	pdf := math.exp(-0.5 * x * x) / math.sqrt(2.0 * math.pi)
	if pdf > 0.0 {
		x -= err / pdf
	}
	return x
}

fn acklam(p f64) f64 {
	a := [
		-3.969683028665376e+01,
		2.209460984245205e+02,
		-2.759285104469687e+02,
		1.383577518672690e+02,
		-3.066479806614716e+01,
		2.506628277459239e+00,
	]
	b := [
		-5.447609879822406e+01,
		1.615858368580409e+02,
		-1.556989798598866e+02,
		6.680131188771972e+01,
		-1.328068155288572e+01,
	]
	c := [
		-7.784894002430293e-03,
		-3.223964580411365e-01,
		-2.400758277161838e+00,
		-2.549732539343734e+00,
		4.374664141464968e+00,
		2.938163982698783e+00,
	]
	d := [
		7.784695709041462e-03,
		3.224671290700398e-01,
		2.445134137142996e+00,
		3.754408661907416e+00,
	]
	p_low := 0.02425
	p_high := 1.0 - p_low
	if p < p_low {
		q := math.sqrt(-2.0 * math.log(p))
		return (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
			((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1.0)
	}
	if p > p_high {
		q := math.sqrt(-2.0 * math.log(1.0 - p))
		return -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
			((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1.0)
	}
	q := p - 0.5
	r := q * q
	return ((((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q) /
		(((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1.0)
}
