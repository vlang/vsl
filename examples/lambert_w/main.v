module main

import math
import vsl.fun

fn main() {
	for x in [f64(-0.1), 0.5, 2.0, 1e200] {
		w := fun.lambert_w0(x)
		println('W_0(${x}) = ${w:.12f}, round trip = ${w * math.exp(w):.12e}')
	}
	for x in [f64(-1.0 / math.e), -0.1, -1e-100] {
		w := fun.lambert_wm1(x)
		println('W_-1(${x}) = ${w:.12f}, round trip = ${w * math.exp(w):.12e}')
	}
}
