module roots

import math

fn circle_hyperbola(x []f64) []f64 {
	return [x[0] * x[0] + x[1] * x[1] - 5.0, x[0] * x[1] - 2.0]
}

fn linear_system(x []f64) []f64 {
	return [2.0 * x[0] + 3.0 * x[1] - 7.0, 5.0 * x[0] - x[1] - 4.0]
}

fn singular_system(x []f64) []f64 {
	return [x[0] - 1.0, 2.0 * x[0] - 2.0]
}

fn non_finite_system(_ []f64) []f64 {
	return [math.nan(), 1.0]
}

fn wrong_shape_system(_ []f64) []f64 {
	return [1.0]
}

fn test_newton_system_solves_nonlinear_equations() {
	result := solve_multivariate_newton(circle_hyperbola,
		initial_state: [f64(1.2), 1.8]
	) or {
		assert false, 'solve failed: ${err}'
		return
	}
	assert result.status == .converged
	assert result.residual_norm < 1e-9
	assert math.abs(result.x[0] * result.x[0] + result.x[1] * result.x[1] - 5.0) < 1e-8
	assert math.abs(result.x[0] * result.x[1] - 2.0) < 1e-8
	assert result.iterations > 0
	assert result.evaluations > result.iterations
}

fn test_newton_system_solves_linear_system() {
	result := solve_multivariate_newton(linear_system,
		initial_state: [f64(0.0), 0.0]
	)!
	assert result.status == .converged
	assert math.abs(result.x[0] - 19.0 / 17.0) < 1e-10
	assert math.abs(result.x[1] - 27.0 / 17.0) < 1e-10
}

fn test_newton_system_reports_singular_jacobian() {
	result := solve_multivariate_newton(singular_system,
		initial_state: [f64(2.0), 0.0]
	)!
	assert result.status == .singular_jacobian
}

fn test_newton_system_reports_bad_callbacks() {
	bad := solve_multivariate_newton(non_finite_system,
		initial_state: [f64(1.0), 1.0]
	)!
	assert bad.status == .non_finite_value
	shaped := solve_multivariate_newton(wrong_shape_system,
		initial_state: [f64(1.0), 1.0]
	)!
	assert shaped.status == .invalid_function_output
}

fn test_newton_system_reports_max_iterations() {
	result := solve_multivariate_newton(circle_hyperbola,
		initial_state: [f64(1.2), 1.8]
		max_iter:      1
	)!
	assert result.status == .max_iterations
	assert result.iterations == 1
}

fn test_newton_system_rejects_invalid_parameters() {
	solve_multivariate_newton(linear_system, initial_state: []) or {
		return
	}
	assert false, 'expected an empty initial state to be rejected'
	solve_multivariate_newton(linear_system,
		initial_state: [f64(0.0), 0.0]
		max_evals:     0
	) or {
		return
	}
	assert false, 'expected zero evaluation budget to be rejected'
	solve_multivariate_newton(linear_system,
		initial_state: [f64(math.nan()), 0.0]
	) or {
		return
	}
	assert false, 'expected a non-finite initial state to be rejected'
}
