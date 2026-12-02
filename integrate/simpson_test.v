module integrate

import math
import vsl.func

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn f_square() func.Fn {
	return func.Fn{
		f: fn (x f64, _ []f64) f64 { return x * x }
	}
}

fn test_trapezoidal() {
	f := f_square()
	assert_close(trapezoidal(f, 0.0, 1.0, 100)!, 1.0 / 3.0, 1e-4)
}

fn test_simpson() {
	f := f_square()
	assert_close(simpson(f, 0.0, 1.0, 100)!, 1.0 / 3.0, 1e-12)
}

fn test_simpson_domains() {
	f := f_square()
	if _ := simpson(f, 0.0, 1.0, 3) {
		assert false, 'expected error for odd n'
	}
	if _ := trapezoidal(f, 0.0, 1.0, 0) {
		assert false, 'expected error for n=0'
	}
}
