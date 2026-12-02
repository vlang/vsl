module main

import vsl.fun

fn main() {
	for x in [1.0, 100.0, 1000.0] {
		i0e := fun.bessel_i0e(x)
		i1e := fun.bessel_i1e(x)
		k0e := fun.bessel_k0e(x)
		k1e := fun.bessel_k1e(x)
		println('x=${x:.1f}: i0e=${i0e}, i1e=${i1e}, k0e=${k0e}, k1e=${k1e}')
	}
	// The exponentials cancel in the Wronskian, so the scaled functions satisfy
	// I0e(x) K1e(x) + I1e(x) K0e(x) = 1/x even where I and K overflow.
	x := 10.0
	w := fun.bessel_i0e(x) * fun.bessel_k1e(x) + fun.bessel_i1e(x) * fun.bessel_k0e(x)
	println('scaled Wronskian at x=${x:.1f}: ${w} (expected ${1.0 / x})')
}
