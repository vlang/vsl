module roots

import math
import vsl.func

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn f_linear() func.Fn {
	return func.Fn{
		f: fn (x f64, _ []f64) f64 { return x - 3.0 }
	}
}

fn f_quadratic() func.Fn {
	return func.Fn{
		f: fn (x f64, _ []f64) f64 { return x * x - 4.0 }
	}
}

fn test_false_position_reference_values() {
	f := f_linear()
	assert_close(false_position(f, 0.0, 5.0, 1e-12, 100)!, 3.0, 1e-12)
	fq := f_quadratic()
	assert_close(false_position(fq, 0.0, 3.0, 1e-12, 100)!, 2.0, 1e-10)
}

fn test_false_position_domains() {
	f := f_linear()
	if _ := false_position(f, 0.0, 1.0, 1e-6, 10) {
		assert false, 'expected error for same-sign bounds'
	}
	if _ := false_position(f, 0.0, 1.0, 0.0, 10) {
		assert false, 'expected error for tol=0'
	}
}

fn f_identity() func.Fn {
	return func.Fn{
		f: fn (x f64, _ []f64) f64 { return x }
	}
}

fn test_false_position_overflow() {
	f := f_identity()
	assert_close(false_position(f, -1e200, 1e200, 1e-12, 100)!, 0.0, 1e-12)
	// Near the f64 limit the interpolation products (and hi - lo) overflow.
	assert_close(false_position(f, -1e308, 1e308, 1e-12, 100)!, 0.0, 1e-12)
}

fn test_false_position_exhaustion() {
	fq := f_quadratic()
	if _ := false_position(fq, 0.0, 3.0, 1e-12, 1) {
		assert false, 'expected convergence error for exhausted budget'
	}
}
