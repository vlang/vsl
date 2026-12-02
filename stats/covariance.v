module stats

import math

// covariance returns the sample covariance of two equal-length samples.
// ddof is the delta degrees of freedom (0 for population, 1 for sample).
fn covariance_impl(x []f64, y []f64, ddof int) !f64 {
	if x.len == 0 || x.len != y.len {
		return error('stats.covariance: samples must be non-empty and equal length')
	}
	if ddof < 0 || ddof >= x.len {
		return error('stats.covariance: ddof must be in [0, n)')
	}
	mut mx := 0.0
	mut my := 0.0
	for i, v in x {
		if math.is_nan(v) || math.is_inf(v, 0) || math.is_nan(y[i]) || math.is_inf(y[i], 0) {
			return error('stats.covariance: samples must be finite')
		}
		mx += v
		my += y[i]
	}
	mx /= f64(x.len)
	my /= f64(x.len)
	mut sum := 0.0
	for i, v in x {
		sum += (v - mx) * (y[i] - my)
	}
	return sum / f64(x.len - ddof)
}

// covariance returns the population covariance of two samples (ddof = 0).
pub fn covariance(x []f64, y []f64) !f64 {
	return covariance_impl(x, y, 0)
}

// sample_covariance returns the sample covariance of two samples (ddof = 1).
pub fn sample_covariance(x []f64, y []f64) !f64 {
	return covariance_impl(x, y, 1)
}

// pearson_correlation returns the Pearson product-moment correlation
// coefficient of two equal-length finite samples.
pub fn pearson_correlation(x []f64, y []f64) !f64 {
	if x.len < 2 || x.len != y.len {
		return error('stats.pearson_correlation: need at least two equal-length observations')
	}
	mut mx := 0.0
	mut my := 0.0
	for i, v in x {
		if math.is_nan(v) || math.is_inf(v, 0) || math.is_nan(y[i]) || math.is_inf(y[i], 0) {
			return error('stats.pearson_correlation: samples must be finite')
		}
		mx += v
		my += y[i]
	}
	mx /= f64(x.len)
	my /= f64(x.len)
	mut sxy := 0.0
	mut sxx := 0.0
	mut syy := 0.0
	for i, v in x {
		dx := v - mx
		dy := y[i] - my
		sxy += dx * dy
		sxx += dx * dx
		syy += dy * dy
	}
	if sxx == 0.0 || syy == 0.0 {
		return 0.0
	}
	return sxy / math.sqrt(sxx * syy)
}
