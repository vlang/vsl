module ode

import math

fn rk45_exp_decay(_ f64, state []f64, _ []f64) []f64 {
	return [-state[0]]
}

fn rk45_harmonic_oscillator(_ f64, state []f64, _ []f64) []f64 {
	return [state[1], -state[0]]
}

fn rk45_van_der_pol(_ f64, state []f64, params []f64) []f64 {
	mu := if params.len > 0 { params[0] } else { 1.0 }
	return [state[1], mu * (1.0 - state[0] * state[0]) * state[1] - state[0]]
}

fn rk45_lotka_volterra(_ f64, state []f64, _ []f64) []f64 {
	return [1.5 * state[0] - state[0] * state[1], state[0] * state[1] - 3.0 * state[1]]
}

fn rk45_unit_rate(_ f64, _ []f64, _ []f64) []f64 {
	return [1.0]
}

fn rk45_non_finite(_ f64, _ []f64, _ []f64) []f64 {
	return [math.nan()]
}

fn rk45_wrong_shape(_ f64, _ []f64, _ []f64) []f64 {
	return [1.0, 2.0]
}

fn rk45_event_four_tenths(_ f64, state []f64, _ []f64) f64 {
	return state[0] - 0.4
}

fn test_rk45_exponential_decay_and_fsal_reuse() {
	res := solve_rk45(rk45_exp_decay, RK45Params{
		t_start:       0.0
		t_end:         5.0
		initial_state: [1.0]
		initial_step:  0.1
		abs_tol:       1e-10
		rel_tol:       1e-8
	})!
	assert res.status == .converged
	assert res.t == 5.0
	assert math.abs(res.state[0] - math.exp(-5.0)) < 1e-8
	assert res.n_accepted > 0
	// With initial_step > 0 and FSAL reuse, 1 initial f-call + 6 calls per step.
	assert res.n_calls == 1 + 6 * res.n_steps
}

fn test_rk45_harmonic_oscillator_energy_conservation_and_dense_output() {
	t_end := 10.0 * math.pi
	samples := [math.pi * 0.5, math.pi, 2.5 * math.pi, 5.0 * math.pi, t_end]
	res := solve_rk45(rk45_harmonic_oscillator, RK45Params{
		t_start:       0.0
		t_end:         t_end
		initial_state: [1.0, 0.0]
		abs_tol:       1e-10
		rel_tol:       1e-9
		output_times:  samples
	})!
	assert res.status == .converged
	assert math.abs(res.state[0] - 1.0) < 1e-7
	assert math.abs(res.state[1]) < 1e-7
	energy := res.state[0] * res.state[0] + res.state[1] * res.state[1]
	assert math.abs(energy - 1.0) < 1e-7
	assert res.sampled_times == samples
	assert res.sampled_states.len == samples.len
	for i, time_val in res.sampled_times {
		assert math.abs(res.sampled_states[i][0] - math.cos(time_val)) < 1e-7
		assert math.abs(res.sampled_states[i][1] + math.sin(time_val)) < 1e-7
	}
}

fn test_rk45_van_der_pol_matches_rk23_with_fewer_evaluations() {
	res45 := solve_rk45(rk45_van_der_pol, RK45Params{
		t_start:         0.0
		t_end:           10.0
		initial_state:   [2.0, 0.0]
		function_params: [1.0]
		abs_tol:         1e-10
		rel_tol:         1e-8
	})!
	res23 := solve_rk23(rk45_van_der_pol, RK23Params{
		t_start:         0.0
		t_end:           10.0
		initial_state:   [2.0, 0.0]
		function_params: [1.0]
		abs_tol:         1e-10
		rel_tol:         1e-8
	})!
	assert res45.status == .converged
	assert res23.status == .converged
	assert math.abs(res45.state[0] - res23.state[0]) < 1e-6
	assert math.abs(res45.state[1] - res23.state[1]) < 1e-6
	assert res45.n_calls * 3 < res23.n_calls
}

fn test_rk45_lotka_volterra_invariant_and_efficiency_vs_rk23() {
	y0 := [10.0, 5.0]
	h0 := y0[0] + y0[1] - 3.0 * math.log(y0[0]) - 1.5 * math.log(y0[1])
	res45 := solve_rk45(rk45_lotka_volterra, RK45Params{
		t_start:       0.0
		t_end:         10.0
		initial_state: y0
		abs_tol:       1e-10
		rel_tol:       1e-8
	})!
	res23 := solve_rk23(rk45_lotka_volterra, RK23Params{
		t_start:       0.0
		t_end:         10.0
		initial_state: y0
		abs_tol:       1e-10
		rel_tol:       1e-8
	})!
	assert res45.status == .converged
	assert res23.status == .converged
	h1 := res45.state[0] + res45.state[1] - 3.0 * math.log(res45.state[0]) -
		1.5 * math.log(res45.state[1])
	assert math.abs(h1 - h0) < 1e-6
	assert math.abs(res45.state[0] - res23.state[0]) < 1e-5
	assert math.abs(res45.state[1] - res23.state[1]) < 1e-5
	assert res45.n_calls * 4 < res23.n_calls
}

fn test_rk45_backward_time_events_and_limits() {
	backward := solve_rk45(rk45_exp_decay, RK45Params{
		t_start:       2.0
		t_end:         0.0
		initial_state: [math.exp(-2.0)]
		abs_tol:       1e-10
		rel_tol:       1e-9
		output_times:  [2.0, 1.0, 0.0]
	})!
	assert backward.status == .converged
	assert backward.t == 0.0
	assert math.abs(backward.state[0] - 1.0) < 1e-8
	assert math.abs(backward.sampled_states[1][0] - math.exp(-1.0)) < 1e-8

	ev := solve_rk45(rk45_unit_rate, RK45Params{
		t_start:        0.0
		t_end:          1.0
		initial_state:  [0.0]
		initial_step:   1.0
		event_function: rk45_event_four_tenths
	})!
	assert ev.status == .event_detected
	assert math.abs(ev.t - 0.4) < 1e-14
	assert math.abs(ev.state[0] - 0.4) < 1e-14

	zero_span := solve_rk45(rk45_non_finite, RK45Params{
		t_start:       1.0
		t_end:         1.0
		initial_state: [2.5]
	})!
	assert zero_span.status == .converged
	assert zero_span.n_calls == 0

	non_finite := solve_rk45(rk45_non_finite, RK45Params{
		t_start:       0.0
		t_end:         1.0
		initial_state: [1.0]
	})!
	assert non_finite.status == .non_finite_function_value

	wrong_shape := solve_rk45(rk45_wrong_shape, RK45Params{
		t_start:       0.0
		t_end:         1.0
		initial_state: [1.0]
	})!
	assert wrong_shape.status == .invalid_function_output

	step_limited := solve_rk45(rk45_exp_decay, RK45Params{
		t_start:       0.0
		t_end:         5.0
		initial_state: [1.0]
		initial_step:  1.0
		abs_tol:       1e-30
		rel_tol:       1e-30
		max_steps:     1
	})!
	assert step_limited.status == .max_steps

	solve_rk45(rk45_exp_decay, RK45Params{
		t_start:       0.0
		t_end:         1.0
		initial_state: [1.0]
		abs_tol:       0.0
		rel_tol:       0.0
	}) or {
		assert err.msg().contains('invalid RK45 parameters')
		return
	}
	assert false, 'expected invalid RK45 tolerances to return error'
}
