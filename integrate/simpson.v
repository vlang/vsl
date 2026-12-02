module integrate

import math
import vsl.func

// trapezoidal integrates f over [a, b] using the composite trapezoidal rule
// with n equal subintervals. n must be positive.
pub fn trapezoidal(f func.Fn, a f64, b f64, n int) !f64 {
	if n <= 0 {
		return error('integrate.trapezoidal: n must be positive')
	}
	if math.is_nan(a) || math.is_inf(a, 0) || math.is_nan(b) || math.is_inf(b, 0) {
		return error('integrate.trapezoidal: bounds must be finite')
	}
	h := (b - a) / f64(n)
	mut sum := 0.5 * (f.eval(a) + f.eval(b))
	for i := 1; i < n; i++ {
		sum += f.eval(a + f64(i) * h)
	}
	return sum * h
}

// simpson integrates f over [a, b] using Simpson's 1/3 rule with n equal
// subintervals (n must be even and positive).
pub fn simpson(f func.Fn, a f64, b f64, n int) !f64 {
	if n <= 0 || n % 2 != 0 {
		return error('integrate.simpson: n must be a positive even integer')
	}
	if math.is_nan(a) || math.is_inf(a, 0) || math.is_nan(b) || math.is_inf(b, 0) {
		return error('integrate.simpson: bounds must be finite')
	}
	h := (b - a) / f64(n)
	mut sum := f.eval(a) + f.eval(b)
	for i := 1; i < n; i++ {
		x := a + f64(i) * h
		if i % 2 == 0 {
			sum += 2.0 * f.eval(x)
		} else {
			sum += 4.0 * f.eval(x)
		}
	}
	return sum * h / 3.0
}
