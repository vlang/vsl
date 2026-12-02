module main

import vsl.fun

fn main() {
	for n in 0 .. 6 {
		println('P_${n}(0.5) = ${fun.legendre(n, 0.5):.12f}')
	}
	// Derivative identity: (1-x^2) P_n'(x) = n (P_{n-1}(x) - x P_n(x)).
	n := 5
	x := 0.3
	h := 1e-6
	derivative := (fun.legendre(n, x + h) - fun.legendre(n, x - h)) / (2.0 * h)
	rhs := f64(n) * (fun.legendre(n - 1, x) - x * fun.legendre(n, x)) / (1.0 - x * x)
	println('identity at n=${n}, x=${x}: derivative=${derivative:.10f}, rhs=${rhs:.10f}')
}
