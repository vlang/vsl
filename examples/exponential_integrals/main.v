// Exponential integrals Ei(x) and E1(x) from vsl.fun.
// Ei uses a series up to x = 40 and an asymptotic expansion beyond it; E1 uses
// a series below 8, a continued fraction to 40, and an asymptotic expansion
// beyond. This example evaluates both branches and checks the identity
// E1(x) = -Ei(-x) for positive x.
module main

import math
import vsl.fun

fn main() {
	println('Exponential integrals:')
	for x in [f64(-8.001), -2.0, -1.0, 0.5, 1.0, 2.0, 8.0, 8.001, 10.0, 40.0, 100.0] {
		if x == 0.0 {
			continue
		}
		if x < 0.0 {
			println('  Ei(${x:9.3f}) = ${fun.ei(x):+.12e}')
		} else {
			println('  Ei(${x:9.3f}) = ${fun.ei(x):+.12e}   E1(${x:9.3f}) = ${fun.e1(x):+.12e}')
		}
	}
	println('')
	println('E1(x) = -Ei(-x):')
	for x in [f64(1.0), 8.0, 8.001, 20.0] {
		diff := fun.e1(x) + fun.ei(-x)
		println('  E1(${x}) + Ei(-${x}) = ${diff:.3e}')
	}
	println('')
	println('Overflow safety:')
	println('  Ei(710) = ${fun.ei(710.0):.6e} (finite), Ei(720) = ${fun.ei(720.0):.6e}')
	println('  Ei prime at 2 = exp(2)/2 = ${math.exp(2.0) / 2.0:.12f}')
}
