module main

import vsl.roots

fn circle_hyperbola(x []f64) []f64 {
	return [x[0] * x[0] + x[1] * x[1] - 5.0, x[0] * x[1] - 2.0]
}

fn linear_system(x []f64) []f64 {
	return [2.0 * x[0] + 3.0 * x[1] - 7.0, 5.0 * x[0] - x[1] - 4.0]
}

fn main() {
	nonlinear := roots.solve_multivariate_newton(circle_hyperbola,
		initial_state: [f64(1.2), 1.8]
	) or {
		eprintln('nonlinear solve failed: ${err}')
		return
	}
	println('nonlinear: x=${nonlinear.x}, norm=${nonlinear.residual_norm:.3e}, ' +
		'iterations=${nonlinear.iterations}, evaluations=${nonlinear.evaluations}, status=${nonlinear.status}')

	linear := roots.solve_multivariate_newton(linear_system,
		initial_state: [f64(0.0), 0.0]
	) or {
		eprintln('linear solve failed: ${err}')
		return
	}
	println('linear: x=${linear.x}, norm=${linear.residual_norm:.3e}, status=${linear.status}')
}
