module stats

import math
import vsl.fun

// proportion_confidence_interval returns the Wilson score two-sided interval
// for a binary proportion x/n at the given confidence level (0, 1).
// The returned interval uses normal-score (Wilson) bounds; `df` is set to
// n-1 for consistency with the shared contract but does not affect the result.
pub fn proportion_confidence_interval(x int, n int, confidence f64) !ConfidenceInterval {
	if n <= 0 || x < 0 || x > n || math.is_nan(confidence) || confidence <= 0.0 || confidence >= 1.0 {
		return error('stats.proportion_confidence_interval: invalid inputs')
	}
	p_hat := f64(x) / f64(n)
	// Two-sided critical z from the standard normal: z = sqrt(2)*erf^{-1}(confidence).
	z := math.sqrt(2.0) * fun.erf_inv(confidence)
	z2 := z * z
	denom := 1.0 + z2 / f64(n)
	center := (p_hat + z2 / (2.0 * f64(n))) / denom
	half_width := (z / denom) * math.sqrt(p_hat * (1.0 - p_hat) / f64(n) + z2 / (4.0 * f64(n) * f64(n)))
	return ConfidenceInterval{
		estimate:   p_hat
		lower:      center - half_width
		upper:      center + half_width
		confidence: confidence
		df:         f64(n - 1)
	}
}
