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

fn test_secant_reference_values() {
	f := f_linear()
	assert_close(secant(f, 0.0, 5.0, 1e-12, 100)!, 3.0, 1e-12)
	fq := f_quadratic()
	// root at 2 (initial guesses near 2)
	assert_close(secant(fq, 1.0, 3.0, 1e-12, 100)!, 2.0, 1e-10)
}

fn test_secant_domains() {
	f := f_linear()
	if _ := secant(f, 0.0, 1.0, 0.0, 10) {
		assert false, 'expected error for tol=0'
	}
	if _ := secant(f, 0.0, 1.0, 1e-6, 0) {
		assert false, 'expected error for max_iter=0'
	}
}
