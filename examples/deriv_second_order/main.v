module main

import math
import vsl.deriv
import vsl.func

fn radial(x f64, _ []f64) f64 {
	return math.exp(-x * x)
}

fn energy(x []f64) f64 {
	return x[0] * x[0] * x[1] + math.sin(x[1])
}

fn main() {
	second, second_error := deriv.second_derivative(func.Fn.new(f: radial), 0.5, 1e-3) or {
		eprintln('could not estimate the second derivative: ${err}')
		return
	}
	println('d2/dx2 exp(-x^2) at 0.5: ${second} +/- ${second_error}')

	point := [2.0, 0.5]
	result := deriv.gradient(energy, point, 1e-3) or {
		eprintln('could not estimate the gradient: ${err}')
		return
	}
	println('Input: ${point}')
	println('Gradient: ${result.values}')
	println('Estimated errors: ${result.error_estimate}')
	println('Function evaluations: ${result.evaluations}')
}
