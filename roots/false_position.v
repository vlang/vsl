module roots

import math
import vsl.func

// false_position finds a root of f in [a, b] using the regula falsi (false
// position) method. f(a) and f(b) must have opposite signs. Returns the
// best estimate or an error if it fails to converge.
pub fn false_position(f func.Fn, a f64, b f64, tol f64, max_iter int) !f64 {
	if math.is_nan(a) || math.is_inf(a, 0) || math.is_nan(b) || math.is_inf(b, 0) {
		return error('roots.false_position: bounds must be finite')
	}
	if math.is_nan(tol) || tol <= 0.0 || max_iter <= 0 {
		return error('roots.false_position: tol must be positive and max_iter positive')
	}
	fa := f.eval(a)
	fb := f.eval(b)
	if math.is_nan(fa) || math.is_inf(fa, 0) || math.is_nan(fb) || math.is_inf(fb, 0) {
		return error('roots.false_position: function must be finite at bounds')
	}
	if (fa > 0.0) == (fb > 0.0) {
		return error('roots.false_position: f(a) and f(b) must have opposite signs')
	}
	mut lo := a
	mut hi := b
	mut flo := fa
	mut fhi := fb
	mut root := 0.5 * (a + b)
	for _ in 0 .. max_iter {
		denom := fhi - flo
		if denom == 0.0 {
			return error('roots.false_position: zero denominator')
		}
		root = (lo * fhi - hi * flo) / denom
		// Overflow-safe fallback when the interpolation products overflow.
		if math.is_nan(root) || math.is_inf(root, 0) {
			root = lo + (hi - lo) * 0.5
		}
		if math.is_nan(root) || math.is_inf(root, 0) {
			return error('roots.false_position: non-finite estimate')
		}
		fr := f.eval(root)
		if math.is_nan(fr) || math.is_inf(fr, 0) {
			return error('roots.false_position: non-finite function value')
		}
		if math.abs(fr) < tol || math.abs(hi - lo) < tol {
			return root
		}
		if (fr > 0.0) == (flo > 0.0) {
			lo = root
			flo = fr
		} else {
			hi = root
			fhi = fr
		}
	}
	return error('roots.false_position: failed to converge')
}
