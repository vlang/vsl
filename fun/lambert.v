module fun

import math

// lambert_w0 returns the principal branch W_0(x) of the Lambert W function,
// the inverse of f(w) = w * exp(w). It satisfies W_0(x) * exp(W_0(x)) = x.
// Domain: finite x >= -1/e, returning values >= -1, plus +inf; NaN is
// returned for x < -1/e, -inf, or NaN input. The Halley iteration stops at a
// relative step of 1e-15 within 64 steps; reference values agree to about
// 1e-13 relative for ordinary inputs and round trips are within 1e-12
// relative for large finite x. Complex arguments and vectorized forms are
// not supported.
pub fn lambert_w0(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	if x == math.inf(1) {
		return math.inf(1)
	}
	if x == math.inf(-1) {
		return math.nan()
	}
	if x < -1.0 / math.e {
		return math.nan()
	}
	if x == -1.0 / math.e {
		return -1.0
	}
	if x == 0.0 {
		return 0.0
	}
	mut w := lambert_w0_initial(x)
	for _ in 0 .. 64 {
		// Halley step for w*exp(w)-x, divided through by exp(w) so that
		// the residual f*fpp cannot overflow for large finite x.
		g := w - x * math.exp(-w)
		fp := w + 1.0
		if fp == 0.0 {
			break
		}
		fpp := w + 2.0
		delta := g / (fp - g * fpp / (2.0 * fp))
		w -= delta
		// Do not accept a step that lands exactly on zero for a nonzero input:
		// cancellation in the residual can make delta == w and falsely satisfy
		// the tolerance while the true root is not zero.
		if math.abs(delta) <= 1e-15 * (1.0 + math.abs(w)) && (x == 0.0 || w != 0.0) {
			break
		}
	}
	return w
}

// lambert_wm1 returns the lower branch W_{-1}(x) of the Lambert W function.
// Domain: -1/e <= x < 0, returning values <= -1; NaN is returned for x >= 0,
// x < -1/e, or NaN input. It uses the same 1e-15 relative-step stopping rule
// and 64-step cap as lambert_w0; reference values agree to about 1e-12
// absolute for moderate negative x, and round trips near zero are within
// 1e-9 relative. Complex arguments and vectorized forms are not supported.
pub fn lambert_wm1(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	if x >= 0.0 || x < -1.0 / math.e {
		return math.nan()
	}
	if x == -1.0 / math.e {
		return -1.0
	}
	mut w := lambert_wm1_initial(x)
	for _ in 0 .. 64 {
		// For very negative w, math.exp(w) underflows to zero. Use the
		// logarithmic form of the residual, w + log(-w) - log(-x), whose
		// derivative 1 + 1/w stays finite, instead of relying on exp(w).
		if w < -700.0 {
			lres := w + math.log(-w) - math.log(-x)
			fp_log := 1.0 + 1.0 / w
			if fp_log == 0.0 {
				break
			}
			delta := lres / fp_log
			w -= delta
			if math.abs(delta) <= 1e-15 * (1.0 + math.abs(w)) {
				break
			}
			continue
		}
		ew := math.exp(w)
		f := w * ew - x
		fp := ew * (w + 1.0)
		if fp == 0.0 {
			break
		}
		fpp := ew * (w + 2.0)
		delta := f / (fp - f * fpp / (2.0 * fp))
		w -= delta
		if math.abs(delta) <= 1e-15 * (1.0 + math.abs(w)) {
			break
		}
	}
	return w
}

fn lambert_w0_initial(x f64) f64 {
	// Small-argument seed: W_0(x) ~ x for |x| << 1, which keeps the Halley
	// iteration from starting on the branch-point expansion for tiny negative
	// inputs (where it would converge to the wrong root).
	if math.abs(x) < 1e-3 {
		return x
	}
	if x >= math.e {
		l := math.log(x)
		mut guess := l - math.log(l)
		if guess < -1.0 {
			guess = -0.5
		}
		return guess
	}
	if x > 0.0 {
		return x / (1.0 + x)
	}
	// -1/e <= x < 0: expansion around the branch point.
	p := math.sqrt(2.0 * (math.e * x + 1.0))
	return -1.0 + p - (1.0 / 3.0) * p * p
}

fn lambert_wm1_initial(x f64) f64 {
	// Branch-point expansion near -1/e.
	if x < -0.3 {
		p := math.sqrt(2.0 * (math.e * x + 1.0))
		return -1.0 - p - (1.0 / 3.0) * p * p
	}
	// Logarithmic asymptotic for x -> 0-.
	l1 := math.log(-x)
	l2 := math.log(-l1)
	return l1 - l2
}
