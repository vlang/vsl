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

fn huge_offset_system(x []f64) []f64 {
	return [x[0] - 1e200]
}

fn tiny_offset_system(x []f64) []f64 {
	return [x[0] - 1e-200]
}

fn steep_scaled_system(x []f64) []f64 {
	return [1e20 * x[0] * x[0] - 2.0]
}

fn test_newton_system_scaled_norm_rejects_overflowed_residual() {
	result := solve_multivariate_newton(huge_offset_system,
		initial_state: [f64(0.0)]
	)!
	assert result.status != .converged, 'an overflowed residual norm must not report convergence'
	assert !math.is_inf(result.residual_norm, 0), 'residual norm must stay finite'
	assert result.residual_norm > 1e199, 'residual norm must preserve the 1e200 magnitude'
}

fn test_newton_system_scaled_norm_rejects_underflowed_residual() {
	result := solve_multivariate_newton(tiny_offset_system,
		initial_state: [f64(0.0)]
		abs_tol:       1e-250
		rel_tol:       0.0
	)!
	assert result.iterations > 0, 'an underflowed residual norm must not converge at the initial point'
	assert result.status == .converged
	assert math.abs(result.x[0] / 1e-200 - 1.0) < 1e-6
}

fn test_newton_system_step_size_stop_reports_large_residual() {
	result := solve_multivariate_newton(steep_scaled_system,
		initial_state: [f64(1e-10)]
	)!
	assert result.status == .precision_limit, 'step-size termination with a large residual must not report convergence'
	assert result.residual_norm > 1e-2, 'expected the documented large residual at step-size termination'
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

fn test_newton_system_rejects_empty_initial_state() {
	solve_multivariate_newton(linear_system, initial_state: []) or {
		return
	}
	assert false, 'expected an empty initial state to be rejected'
}

fn test_newton_system_rejects_zero_evaluation_budget() {
	solve_multivariate_newton(linear_system,
		initial_state: [f64(0.0), 0.0]
		max_evals:     0
	) or {
		return
	}
	assert false, 'expected zero evaluation budget to be rejected'
}

fn test_newton_system_rejects_non_finite_initial_state() {
	solve_multivariate_newton(linear_system,
		initial_state: [f64(math.nan()), 0.0]
	) or {
		return
	}
	assert false, 'expected a non-finite initial state to be rejected'
}

fn discontinuous_huge_system(x []f64) []f64 {
	return [if x[0] < 0.0 { -1e308 } else { 1e308 }]
}

fn test_newton_system_reports_non_finite_jacobian() {
	result := solve_multivariate_newton(discontinuous_huge_system,
		initial_state: [f64(-1e-8)]
	)!
	assert result.status == .non_finite_value, 'an overflowed Jacobian entry must not be a precision limit'
}

fn test_newton_system_struct_solver_matches_function() {
	mut solver := MultivariateNewton.new_with_params(linear_system,
		initial_state: [f64(0.0), 0.0]
	)
	result := solver.solve()!
	assert result.status == .converged
	assert math.abs(result.x[0] - 19.0 / 17.0) < 1e-10
	assert math.abs(result.x[1] - 27.0 / 17.0) < 1e-10
}
