module main

import math
import vsl.func
import vsl.fun
import vsl.ode
import vsl.roots

fn exponential(_ f64, state []f64, _ []f64) []f64 {
	return [state[0]]
}

fn quadratic(t f64, _ []f64) f64 {
	return t * t - 2.0
}

fn main() {
	period := 4.0 * fun.ellipk(0.5)! / math.sqrt(9.80665)
	result := ode.solve_rk23(exponential,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      0.5
	) or {
		eprintln('ODE solve failed: ${err}')
		return
	}
	println('pendulum period=${period:.12f}')
	println('ODE y=${result.state[0]:.12f}, steps=${result.n_steps}, status=${result.status}')

	mut solver := roots.Brent.new_with_params(func.Fn{
		f: quadratic
	}, x1: 1.0, x2: 2.0, tol: 1e-12)
	root := solver.solve() or {
		eprintln('root solve failed: ${err}')
		return
	}
	println('sqrt(2) approximation=${root.x:.12f}, iterations=${root.n_iter}, status=${root.status}')
	println('J0(1)=${fun.bessel_j0(1.0):.12f}, erf(1)=${fun.erf(1.0):.12f}, gamma(5)=${fun.gamma(5.0):.12f}')
}
