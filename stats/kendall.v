module stats

import math

// kendall_tau_b returns the Kendall rank correlation coefficient (tau-b)
// for two equal-length finite samples, with tie correction.
pub fn kendall_tau_b(x []f64, y []f64) !f64 {
	if x.len < 2 || x.len != y.len {
		return error('stats.kendall_tau_b: need at least two equal-length observations')
	}
	for i, v in x {
		if math.is_nan(v) || math.is_inf(v, 0) || math.is_nan(y[i]) || math.is_inf(y[i], 0) {
			return error('stats.kendall_tau_b: samples must be finite')
		}
	}
	n := x.len
	mut concordant := i64(0)
	mut discordant := i64(0)
	mut ties_x := i64(0)
	mut ties_y := i64(0)
	for i := 0; i < n - 1; i++ {
		for j := i + 1; j < n; j++ {
			dx := x[j] - x[i]
			dy := y[j] - y[i]
			if dx == 0.0 && dy == 0.0 {
				continue
			}
			if dx == 0.0 {
				ties_x++
				continue
			}
			if dy == 0.0 {
				ties_y++
				continue
			}
			if (dx > 0.0) == (dy > 0.0) {
				concordant++
			} else {
				discordant++
			}
		}
	}
	denom_x := f64(concordant + discordant + ties_x)
	denom_y := f64(concordant + discordant + ties_y)
	denom := math.sqrt(denom_x * denom_y)
	if denom == 0.0 {
		return 0.0
	}
	return f64(concordant - discordant) / denom
}
