module main

import math
import vsl.fun

fn main() {
	for order in [f64(0.0), 0.5, 1.0, 1.5] {
		x := 2.5
		j := fun.bessel_jv(order, x) or {
			eprintln('bessel_jv failed: ${err}')
			return
		}
		i := fun.bessel_iv(order, x) or {
			eprintln('bessel_iv failed: ${err}')
			return
		}
		println('order=${order:.1f}: J=${j:.10f}, I=${i:.10f}')
	}
	exact := math.sqrt(2.0 / (math.pi * 2.5)) * math.sin(2.5)
	half := fun.bessel_jv(0.5, 2.5) or {
		eprintln('bessel_jv failed: ${err}')
		return
	}
	println('J(1/2, 2.5) analytic=${exact:.10f}, computed=${half:.10f}')
}
