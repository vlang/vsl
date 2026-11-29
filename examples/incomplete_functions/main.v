module main

import math
import vsl.fun

fn main() {
	for shape in [f64(0.5), 1.0, 2.0] {
		x := 1.5
		p := fun.gammainc(shape, x) or {
			eprintln('gammainc failed: ${err}')
			return
		}
		q := fun.gammaincc(shape, x) or {
			eprintln('gammaincc failed: ${err}')
			return
		}
		println('P(${shape}, ${x})=${p:.10f}, Q=${q:.10f}, sum=${p + q:.10f}')
	}
	for x in [f64(0.2), 0.5, 0.8] {
		value := fun.betainc(2.0, 3.0, x) or {
			eprintln('betainc failed: ${err}')
			return
		}
		println('I_${x}(2, 3)=${value:.10f}')
	}
	// Analytic checks: P(1/2, x) = erf(sqrt(x)); I_x(1, 1) = x.
	half := fun.gammainc(0.5, 2.0)!
	println('P(1/2, 2) analytic=${math.erf(math.sqrt(2.0)):.10f}, computed=${half:.10f}')
}
