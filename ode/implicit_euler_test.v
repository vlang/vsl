module ode

import math

fn stiff_manifold(t f64, y []f64, _ []f64) []f64 {
	return [-1000.0 * (y[0] - math.cos(t)) - math.sin(t)]
}

fn stiff_decay(_ f64, y []f64, _ []f64) []f64 {
	return [-1000.0 * y[0]]
}

fn growing_exponential(_ f64, y []f64, _ []f64) []f64 {
	return [y[0]]
}

fn bad_shape(_ f64, y []f64, _ []f64) []f64 {
	return [y[0], y[0]]
}

fn non_finite_derivative(_ f64, _ []f64, _ []f64) []f64 {
	return [math.nan()]
}

fn test_implicit_euler_handles_stiff_manifold() {
	result := solve_implicit_euler(stiff_manifold,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(0.0)]
		initial_step:  0.1
		max_step:      1.0
		abs_tol:       1e-6
		rel_tol:       1e-4
	) or {
		assert false, 'stiff solve failed: ${err}'
		return
	}
	assert result.status == .converged
	assert math.abs(result.t - 1.0) < 1e-12
	assert math.abs(result.state[0] - math.cos(1.0)) < 1e-3
	assert result.n_accepted > 0
	assert result.n_calls > 0
}

fn test_implicit_euler_decay_is_stable() {
	result := solve_implicit_euler(stiff_decay,
		t_start:       0.0
		t_end:         0.001
		initial_state: [f64(1.0)]
		initial_step:  0.001
		max_step:      0.01
		abs_tol:       1e-6
		rel_tol:       1e-4
	) or {
		assert false, 'stiff decay solve failed: ${err}'
		return
	}
	assert result.status == .converged
	assert result.state[0] > 0.0
	assert math.abs(result.state[0] - math.exp(-1.0)) < 5e-3
}

fn test_implicit_euler_integrates_backwards() {
	result := solve_implicit_euler(growing_exponential,
		t_start:       0.0
		t_end:         -1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      0.5
		abs_tol:       1e-9
		rel_tol:       1e-6
	) or {
		assert false, 'backward solve failed: ${err}'
		return
	}
	assert result.status == .converged
	assert math.abs(result.t + 1.0) < 1e-12
	assert math.abs(result.state[0] - math.exp(-1.0)) < 5e-4
}

fn test_implicit_euler_zero_interval() {
	result := solve_implicit_euler(stiff_decay,
		t_start:       1.0
		t_end:         1.0
		initial_state: [f64(2.0)]
		initial_step:  0.1
		max_step:      0.1
	)!
	assert result.status == .converged
	assert result.state[0] == 2.0
	assert result.n_steps == 0
}

fn test_implicit_euler_reports_max_steps() {
	result := solve_implicit_euler(stiff_manifold,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(0.0)]
		initial_step:  0.1
		max_step:      1.0
		abs_tol:       1e-6
		rel_tol:       1e-4
		max_steps:     1
	)!
	assert result.status == .max_steps
	assert result.t < 1.0
}

fn test_implicit_euler_rejects_non_positive_initial_step() {
	solve_implicit_euler(stiff_decay,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.0
		max_step:      1.0
	) or {
		assert err.msg().contains('invalid implicit Euler parameters')
		return
	}
	assert false, 'expected a non-positive initial step to be rejected'
}

fn test_implicit_euler_rejects_zero_tolerances() {
	solve_implicit_euler(stiff_decay,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		abs_tol:       0.0
		rel_tol:       0.0
	) or {
		assert err.msg().contains('invalid implicit Euler parameters')
		return
	}
	assert false, 'expected zero tolerances to be rejected'
}

fn test_implicit_euler_rejects_non_finite_initial_state() {
	solve_implicit_euler(stiff_decay,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(math.nan())]
		initial_step:  0.1
		max_step:      1.0
	) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'expected a non-finite initial state to be rejected'
}

fn test_implicit_euler_reports_bad_callbacks() {
	shaped := solve_implicit_euler(bad_shape,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      0.1
	)!
	assert shaped.status == .invalid_function_output

	non_finite := solve_implicit_euler(non_finite_derivative,
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      0.1
	)!
	assert non_finite.status == .non_finite_function_value
}

fn zero_derivative(_ f64, _ []f64, _ []f64) []f64 {
	return [0.0]
}

fn stiff_cubic(_ f64, y []f64, _ []f64) []f64 {
	d := y[0] - 1.0
	return [-100.0 * (d * d * (y[0] + 2.0))]
}

fn test_implicit_euler_zero_derivative_converges_and_counts() {
	result := solve_implicit_euler(zero_derivative,
		t_start:       0.0
		t_end:         2.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
	)!
	assert result.status == .converged
	assert result.t == 2.0
	assert result.state[0] == 1.0
	// The exact solution has zero estimated error, so the step must grow
	// instead of shrinking until t + step stops advancing.
	assert result.n_rejected == 0
	// Accounting contract: every Newton iteration performs exactly 1 + n
	// derivative evaluations (the derivative plus one finite-difference
	// Jacobian column per state), and the zero residual converges in one
	// iteration per implicit step, three steps per attempt, all accepted.
	assert result.n_newton > 0
	assert result.n_newton == 3 * result.n_steps
	assert result.n_calls == 2 * result.n_newton
	assert result.n_calls == 6 * result.n_steps
}

fn test_implicit_euler_tiny_interval_reports_max_steps() {
	result := solve_implicit_euler(stiff_decay,
		t_start:       0.0
		t_end:         1e-12
		initial_state: [f64(1.0)]
		initial_step:  9e-13
		max_step:      9e-13
		max_steps:     1
	)!
	assert result.status == .max_steps
	assert result.t < 1e-12
}

fn stiff_valid_params() ImplicitEulerParams {
	return ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
	}
}

fn implicit_params_rejected(params ImplicitEulerParams) bool {
	solve_implicit_euler(stiff_decay, params) or { return true }
	return false
}

fn test_implicit_euler_rejects_every_invalid_parameter() {
	// A valid parameter set must succeed so the helper cannot reject everything.
	valid := solve_implicit_euler(stiff_decay, stiff_valid_params()) or {
		assert false, 'valid parameters were rejected: ${err}'
		return
	}
	assert valid.status == .converged

	// Each case is asserted independently: a single `or { return }` would
	// skip every case after the first rejection.
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  -0.1
		max_step:      1.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      0.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		abs_tol:       -1e-9
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		rel_tol:       -1e-6
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       math.nan()
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         math.inf(1)
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: []f64{}
		initial_step:  0.1
		max_step:      1.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		max_steps:     0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		max_evals:     0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:         0.0
		t_end:           1.0
		initial_state:   [f64(1.0)]
		initial_step:    0.1
		max_step:        1.0
		newton_max_iter: 0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		newton_tol:    0.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  0.1
		max_step:      1.0
		newton_tol:    math.nan()
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(1.0)]
		initial_step:  math.inf(1)
		max_step:      1.0
	})
	assert implicit_params_rejected(ImplicitEulerParams{
		t_start:         0.0
		t_end:           1.0
		initial_state:   [f64(1.0)]
		initial_step:    0.1
		max_step:        1.0
		function_params: [f64(math.nan())]
	})
}

fn test_implicit_euler_retries_newton_after_large_step() {
	result := solve_implicit_euler(stiff_cubic,
		t_start:       0.0
		t_end:         0.5
		initial_state: [f64(0.0)]
		initial_step:  1.0
		max_step:      1.0
		abs_tol:       1e-6
		rel_tol:       1e-4
		max_steps:     10000
	)!
	assert result.status == .converged
	assert result.n_rejected > 0
	assert math.abs(result.state[0] + 2.0) < 1e-6
}
