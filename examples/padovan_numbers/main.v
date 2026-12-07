module main

import vsl.fun

fn main() {
	for n in 0 .. 10 {
		println('P(${n}) = ${fun.padovan(n):.0f}')
	}
	println('P(10) = P(8) + P(7) = ${fun.padovan(8) + fun.padovan(7):.0f}')
}
