module main

import vsl.fun

fn main() {
	for x in [0.0, 0.5, 0.99] {
		p20 := fun.associated_legendre(2, 0, x)
		p43 := fun.associated_legendre(4, 3, x)
		p160 := fun.associated_legendre(160, 160, x)
		println('x=${x:.2f}: P_2^0=${p20}, P_4^3=${p43}, P_160^160=${p160}')
	}
	// Parity identity: P_l^m(-x) = (-1)^(l+m) P_l^m(x).
	x := 0.5
	p := fun.associated_legendre(5, 2, x)
	pneg := fun.associated_legendre(5, 2, -x)
	println('parity at x=${x:.2f}: P_5^2(-x)=${pneg}, -P_5^2(x)=${-p}')
	println('endpoints: P_160^160(+1)=${fun.associated_legendre(160, 160, 1.0)}, P_160^160(-1)=${fun.associated_legendre(160, 160, -1.0)}')
}
