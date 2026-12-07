module main

import vsl.fun

fn main() {
	for n in 0 .. 4 {
		println('C_${n}^0.5(0.5) = ${fun.gegenbauer(n, 0.5, 0.5):.10f}')
	}
	x := 0.25
	println('C_2^1(${x}) = ${fun.gegenbauer(2, 1.0, x):.10f}')
}
