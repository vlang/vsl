// Dawson's integral F(x) = exp(-x^2) * integral_0^x exp(t^2) dt.
// This example evaluates both branches of vsl.fun.dawson and checks the
// odd-symmetry identity across the series/asymptotic boundary at |x| = 5.
module main

import vsl.fun

fn main() {
	println('Dawson integral F(x):')
	for x in [f64(0.5), 1.0, 2.0, 4.0, 5.0, 5.001, 6.0, 10.0, 20.0, 50.0] {
		method := if x <= 5.0 { 'series' } else { 'asymptotic' }
		println('  F(${x:8.3f}) = ${fun.dawson(x):.12f}  (${method})')
	}
	println('')
	println('Odd symmetry around the branch boundary:')
	for x in [f64(4.5), 5.0, 5.5, 10.0] {
		diff := fun.dawson(-x) + fun.dawson(x)
		println('  F(-${x}) + F(${x}) = ${diff:.3e}')
	}
}
