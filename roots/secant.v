module roots

import math
import vsl.func

// secant finds a root of f in the sense of the secant method starting from
// x0 and x1. It returns the best estimate and an error if it fails to
// converge within max_iter iterations or encounters a zero denominator.
pub fn secant(f func.Fn, x0 f64, x1 f64, tol f64, max_iter int) !f64 {
	if math.is_nan(x0) || math.is_inf(x0, 0) || math.is_nan(x1) || math.is_inf(x1, 0) {
		return error('roots.secant: initial guesses must be finite')
	}
	if math.is_nan(tol) || tol <= 0.0 || max_iter <= 0 {
		return error('roots.secant: tol must be positive and max_iter positive')
	}
	mut a := x0
	mut b := x1
	mut fa := f.eval(a)
	mut fb := f.eval(b)
	if math.is_nan(fa) || math.is_inf(fa, 0) || math.is_nan(fb) || math.is_inf(fb, 0) {
		return error('roots.secant: function must be finite at initial guesses')
	}
	for _ in 0 .. max_iter {
		if math.abs(fb) < tol {
			return b
		}
		denom := fb - fa
		if denom == 0.0 {
			return error('roots.secant: zero denominator (horizontal secant)')
		}
		next := b - fb * (b - a) / denom
		a = b
		fa = fb
		b = next
		fb = f.eval(b)
		if math.is_nan(fb) || math.is_inf(fb, 0) {
			return error('roots.secant: non-finite function value')
		}
		if math.abs(b - a) < tol {
			return b
		}
	}
	return b
}
