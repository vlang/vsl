module fun

import math

// mse returns the mean squared error between predictions and targets.
pub fn mse(predictions []f64, targets []f64) !f64 {
	if predictions.len == 0 || predictions.len != targets.len {
		return error('fun.mse: samples must be non-empty and equal length')
	}
	mut sum := 0.0
	for i, p in predictions {
		if math.is_nan(p) || math.is_inf(p, 0) || math.is_nan(targets[i]) || math.is_inf(targets[i], 0) {
			return error('fun.mse: values must be finite')
		}
		d := p - targets[i]
		sum += d * d
	}
	return sum / f64(predictions.len)
}

// mae returns the mean absolute error.
pub fn mae(predictions []f64, targets []f64) !f64 {
	if predictions.len == 0 || predictions.len != targets.len {
		return error('fun.mae: samples must be non-empty and equal length')
	}
	mut sum := 0.0
	for i, p in predictions {
		if math.is_nan(p) || math.is_inf(p, 0) || math.is_nan(targets[i]) || math.is_inf(targets[i], 0) {
			return error('fun.mae: values must be finite')
		}
		sum += math.abs(p - targets[i])
	}
	return sum / f64(predictions.len)
}

// binary_cross_entropy returns the mean binary cross-entropy loss. Targets
// must be 0 or 1; predictions are clipped to [eps, 1-eps] for stability.
pub fn binary_cross_entropy(predictions []f64, targets []f64, eps f64) !f64 {
	if predictions.len == 0 || predictions.len != targets.len {
		return error('fun.binary_cross_entropy: samples must be non-empty and equal length')
	}
	if eps <= 0.0 || eps >= 0.5 {
		return error('fun.binary_cross_entropy: eps must be in (0, 0.5)')
	}
	mut sum := 0.0
	for i, p in predictions {
		if math.is_nan(p) || math.is_inf(p, 0) || math.is_nan(targets[i]) || math.is_inf(targets[i], 0) {
			return error('fun.binary_cross_entropy: values must be finite')
		}
		if targets[i] != 0.0 && targets[i] != 1.0 {
			return error('fun.binary_cross_entropy: targets must be 0 or 1')
		}
		clipped := if p < eps {
			eps
		} else if p > 1.0 - eps {
			1.0 - eps
		} else {
			p
		}
		if targets[i] == 1.0 {
			sum -= math.log(clipped)
		} else {
			sum -= math.log(1.0 - clipped)
		}
	}
	return sum / f64(predictions.len)
}

// huber returns the mean Huber loss with the given delta threshold.
pub fn huber(predictions []f64, targets []f64, delta f64) !f64 {
	if predictions.len == 0 || predictions.len != targets.len {
		return error('fun.huber: samples must be non-empty and equal length')
	}
	if math.is_nan(delta) || math.is_inf(delta, 0) || delta <= 0.0 {
		return error('fun.huber: delta must be positive and finite')
	}
	mut sum := 0.0
	for i, p in predictions {
		if math.is_nan(p) || math.is_inf(p, 0) || math.is_nan(targets[i]) || math.is_inf(targets[i], 0) {
			return error('fun.huber: values must be finite')
		}
		d := math.abs(p - targets[i])
		if d <= delta {
			sum += 0.5 * d * d
		} else {
			sum += delta * (d - 0.5 * delta)
		}
	}
	return sum / f64(predictions.len)
}
