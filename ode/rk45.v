module ode

import math

// RK45Status reports why the Dormand-Prince adaptive integrator stopped.
pub enum RK45Status {
	converged
	max_steps
	max_evaluations
	non_finite_function_value
	invalid_function_output
	precision_limit
	non_finite_estimate
	event_detected
	non_finite_event_value
}

// RK45Params configures an adaptive Dormand-Prince 5(4) initial-value solve.
@[params]
pub struct RK45Params {
pub:
	t_start         f64
	t_end           f64
	initial_state   []f64 @[required]
	function_params []f64
	output_times    []f64
	initial_step    f64
	max_step        f64
	abs_tol         f64 = 1e-9
	rel_tol         f64 = 1e-6
	max_steps       int = 100000
	max_evals       int = 400000
	event_function  ?ODEEventFunction
}

// RK45Result contains the last accepted state and adaptive-step diagnostics.
pub struct RK45Result {
pub:
	t              f64
	state          []f64
	sampled_times  []f64
	sampled_states [][]f64
	error_norm     f64
	n_calls        int
	n_event_calls  int
	n_steps        int
	n_accepted     int
	n_rejected     int
	status         RK45Status
}

struct RK45EvaluationState {
mut:
	calls          int
	event_calls    int
	status         RK45Status
	limit          int
	direction      f64
	output_times   []f64
	output_index   int
	sampled_times  []f64
	sampled_states [][]f64
}

// Dormand-Prince 5(4) Butcher tableau constants.
const dp_c2 = 1.0 / 5.0
const dp_c3 = 3.0 / 10.0
const dp_c4 = 4.0 / 5.0
const dp_c5 = 8.0 / 9.0

const dp_a21 = 1.0 / 5.0

const dp_a31 = 3.0 / 40.0
const dp_a32 = 9.0 / 40.0

const dp_a41 = 44.0 / 45.0
const dp_a42 = -56.0 / 15.0
const dp_a43 = 32.0 / 9.0

const dp_a51 = 19372.0 / 6561.0
const dp_a52 = -25360.0 / 2187.0
const dp_a53 = 64448.0 / 6561.0
const dp_a54 = -212.0 / 729.0

const dp_a61 = 9017.0 / 3168.0
const dp_a62 = -355.0 / 33.0
const dp_a63 = 46732.0 / 5247.0
const dp_a64 = 49.0 / 176.0
const dp_a65 = -5103.0 / 18656.0

const dp_b1 = 35.0 / 384.0
const dp_b3 = 500.0 / 1113.0
const dp_b4 = 125.0 / 192.0
const dp_b5 = -2187.0 / 6784.0
const dp_b6 = 11.0 / 84.0

// Error estimator weights e = b - b_hat (5th order minus 4th order).
const dp_e1 = 71.0 / 57600.0
const dp_e3 = -71.0 / 16695.0
const dp_e4 = 71.0 / 1920.0
const dp_e5 = -17253.0 / 339200.0
const dp_e6 = 22.0 / 525.0
const dp_e7 = -1.0 / 40.0

// Hairer-Norsett-Wanner 4th-order dense output coefficients.
const dp_d1 = -12715105075.0 / 11282082432.0
const dp_d3 = 87487479700.0 / 32700410799.0
const dp_d4 = -10690763975.0 / 1880347072.0
const dp_d5 = 701980252875.0 / 199316789632.0
const dp_d6 = -1453857185.0 / 822651844.0
const dp_d7 = 69997945.0 / 29380423.0

// solve_rk45 integrates y'=f(t,y) from t_start to t_end using adaptive
// Dormand-Prince 5(4) steps with FSAL stage reuse and a PI step-size controller.
pub fn solve_rk45(f ODEFunction, params RK45Params) !RK45Result {
	if !finite_value(params.t_start) || !finite_value(params.t_end)
		|| params.initial_state.len == 0 || !finite_value(params.initial_step)
		|| !finite_value(params.max_step) || !finite_value(params.abs_tol)
		|| !finite_value(params.rel_tol) || params.initial_step < 0.0 || params.max_step < 0.0
		|| params.abs_tol < 0.0 || params.rel_tol < 0.0
		|| (params.abs_tol == 0.0 && params.rel_tol == 0.0) || params.max_steps < 1
		|| params.max_evals < 1 {
		return error('invalid RK45 parameters')
	}
	for value in params.initial_state {
		if !finite_value(value) {
			return error('RK45 initial state must contain only finite values')
		}
	}
	for value in params.function_params {
		if !finite_value(value) {
			return error('RK45 function parameters must contain only finite values')
		}
	}
	direction := if params.t_start <= params.t_end { 1.0 } else { -1.0 }
	if !valid_output_times(params.output_times, params.t_start, params.t_end, direction) {
		return error('RK45 output times must be finite, ordered, and within the integration interval')
	}
	mut evaluation := RK45EvaluationState{
		limit:        params.max_evals
		direction:    direction
		output_times: params.output_times.clone()
	}
	rk45_sample_initial_state(params.t_start, params.initial_state, mut evaluation)
	mut event_value := 0.0
	mut has_event := false
	if event_function := params.event_function {
		has_event = true
		event_value = rk45_evaluate_event(event_function, params.t_start, params.initial_state,
			params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(params.t_start, params.initial_state, 0.0, evaluation, 0, 0,
				0, evaluation.status)
		}
		if event_value == 0.0 {
			return rk45_result(params.t_start, params.initial_state, 0.0, evaluation, 0, 0,
				0, .event_detected)
		}
	}
	if params.t_start == params.t_end {
		return rk45_result(params.t_end, params.initial_state, 0.0, evaluation, 0, 0, 0,
			.converged)
	}
	span := math.abs(params.t_end - params.t_start)
	if !finite_value(span) {
		return error('RK45 integration span must be finite')
	}

	dim := params.initial_state.len
	mut state := params.initial_state.clone()
	mut t := params.t_start
	mut k1 := rk45_evaluate(f, t, state, params.function_params, mut evaluation)
	if evaluation.status != .converged {
		return rk45_result(t, state, 0.0, evaluation, 0, 0, 0, evaluation.status)
	}

	mut step_size := if params.initial_step > 0.0 {
		params.initial_step
	} else {
		rk45_select_initial_step(f, t, state, k1, direction, span, params, mut evaluation)
	}
	if evaluation.status != .converged {
		return rk45_result(t, state, 0.0, evaluation, 0, 0, 0, evaluation.status)
	}
	if params.max_step > 0.0 {
		step_size = math.min(step_size, params.max_step)
	}
	step_size = math.min(step_size, span)

	mut stage := []f64{len: dim}
	mut candidate := []f64{len: dim}
	mut n_steps := 0
	mut n_accepted := 0
	mut n_rejected := 0
	mut last_error_norm := 0.0
	mut prev_error := 1.0
	mut has_prev_error := false
	mut step_rejected := false

	for t != params.t_end {
		if n_steps >= params.max_steps {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .max_steps)
		}
		remaining := math.abs(params.t_end - t)
		step := direction * math.min(step_size, remaining)
		if step == 0.0 || t + step == t {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .precision_limit)
		}
		reaches_end := step_size >= remaining
		step_end := if reaches_end { params.t_end } else { t + step }
		n_steps++

		for i in 0 .. dim {
			stage[i] = state[i] + step * dp_a21 * k1[i]
		}
		if !finite_state(stage) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}
		k2 := rk45_evaluate(f, t + step * dp_c2, stage, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		for i in 0 .. dim {
			stage[i] = state[i] + step * (dp_a31 * k1[i] + dp_a32 * k2[i])
		}
		if !finite_state(stage) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}
		k3 := rk45_evaluate(f, t + step * dp_c3, stage, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		for i in 0 .. dim {
			stage[i] = state[i] + step * (dp_a41 * k1[i] + dp_a42 * k2[i] + dp_a43 * k3[i])
		}
		if !finite_state(stage) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}
		k4 := rk45_evaluate(f, t + step * dp_c4, stage, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		for i in 0 .. dim {
			stage[i] = state[i] +
				step * (dp_a51 * k1[i] + dp_a52 * k2[i] + dp_a53 * k3[i] + dp_a54 * k4[i])
		}
		if !finite_state(stage) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}
		k5 := rk45_evaluate(f, t + step * dp_c5, stage, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		for i in 0 .. dim {
			stage[i] = state[i] +
				step * (dp_a61 * k1[i] + dp_a62 * k2[i] + dp_a63 * k3[i] + dp_a64 * k4[i] + dp_a65 * k5[i])
		}
		if !finite_state(stage) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}
		k6 := rk45_evaluate(f, step_end, stage, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		for i in 0 .. dim {
			candidate[i] = state[i] +
				step * (dp_b1 * k1[i] + dp_b3 * k3[i] + dp_b4 * k4[i] + dp_b5 * k5[i] + dp_b6 * k6[i])
		}
		if !finite_state(candidate) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}

		// FSAL stage k7 = f(step_end, candidate); reused as k1 on next accepted step.
		k7 := rk45_evaluate(f, step_end, candidate, params.function_params, mut evaluation)
		if evaluation.status != .converged {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, evaluation.status)
		}

		mut error_sq := 0.0
		for i in 0 .. dim {
			error_val := step * (dp_e1 * k1[i] + dp_e3 * k3[i] + dp_e4 * k4[i] +
				dp_e5 * k5[i] + dp_e6 * k6[i] + dp_e7 * k7[i])
			scale := params.abs_tol + params.rel_tol * math.max(math.abs(state[i]),
				math.abs(candidate[i]))
			if scale == 0.0 {
				if error_val != 0.0 {
					error_sq = math.inf(1)
					break
				}
			} else {
				ratio := error_val / scale
				error_sq += ratio * ratio
			}
		}
		last_error_norm = math.sqrt(error_sq / f64(dim))
		if math.is_nan(last_error_norm) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .non_finite_estimate)
		}

		if last_error_norm <= 1.0 {
			step_start := t
			need_dense := has_event || evaluation.output_index < evaluation.output_times.len
			step_start_state := if need_dense { state.clone() } else { []f64{} }
			mut reached_event := false
			mut event_time := step_end
			mut event_state := []f64{}
			if event_function := params.event_function {
				next_event_value := rk45_evaluate_event(event_function, step_end, candidate,
					params.function_params, mut evaluation)
				if evaluation.status != .converged {
					return rk45_result(step_start, step_start_state, last_error_norm,
						evaluation, n_steps, n_accepted, n_rejected, evaluation.status)
				}
				if event_crossed(event_value, next_event_value) {
					location := rk45_localize_event(event_function, step_start,
						step_start_state, step_end, candidate, k1, k3, k4, k5, k6, k7,
						event_value, next_event_value, params.function_params, mut evaluation)
					if evaluation.status != .converged {
						return rk45_result(step_start, step_start_state, last_error_norm,
							evaluation, n_steps, n_accepted, n_rejected, evaluation.status)
					}
					event_time = location.t
					event_state = location.state
					reached_event = true
				} else {
					event_value = next_event_value
				}
			}
			if evaluation.output_index < evaluation.output_times.len {
				rk45_sample_interval(step_start, step_start_state, step_end, candidate, k1,
					k3, k4, k5, k6, k7, if reached_event { event_time } else { step_end }, mut
					evaluation)
				if evaluation.status != .converged {
					return rk45_result(step_start, step_start_state, last_error_norm,
						evaluation, n_steps, n_accepted, n_rejected, evaluation.status)
				}
			}
			if reached_event {
				n_accepted++
				return rk45_result(event_time, event_state, last_error_norm, evaluation,
					n_steps, n_accepted, n_rejected, .event_detected)
			}
			for i in 0 .. dim {
				state[i] = candidate[i]
			}
			unsafe {
				k1 = k7
			}
			t = step_end
			n_accepted++
			if t == params.t_end {
				return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
					n_rejected, .converged)
			}
			step_size = rk45_pi_next_step(step_size, last_error_norm, prev_error, has_prev_error,
				step_rejected, params.max_step, span)
			prev_error = math.max(last_error_norm, 1e-4)
			has_prev_error = true
			step_rejected = false
		} else {
			n_rejected++
			step_rejected = true
			has_prev_error = false
			factor := if !finite_value(last_error_norm) {
				0.1
			} else {
				math.max(0.1, math.min(0.5, 0.9 * math.pow(1.0 / last_error_norm, 0.2)))
			}
			step_size = math.min(step_size * factor, span)
			if params.max_step > 0.0 {
				step_size = math.min(step_size, params.max_step)
			}
		}
		if step_size == 0.0 || !finite_value(step_size) {
			return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
				n_rejected, .precision_limit)
		}
	}
	return rk45_result(t, state, last_error_norm, evaluation, n_steps, n_accepted,
		n_rejected, .converged)
}

fn rk45_select_initial_step(f ODEFunction, t0 f64, y0 []f64, f0 []f64, direction f64, span f64, params RK45Params, mut evaluation RK45EvaluationState) f64 {
	dim := y0.len
	mut d0_sq := 0.0
	mut d1_sq := 0.0
	mut scale := []f64{len: dim}
	for i in 0 .. dim {
		sc := params.abs_tol + params.rel_tol * math.abs(y0[i])
		scale[i] = if sc > 0.0 { sc } else { 1.0 }
		r0 := y0[i] / scale[i]
		r1 := f0[i] / scale[i]
		d0_sq += r0 * r0
		d1_sq += r1 * r1
	}
	d0 := math.sqrt(d0_sq / f64(dim))
	d1 := math.sqrt(d1_sq / f64(dim))
	mut h0 := if d0 < 1e-5 || d1 < 1e-5 { 1e-6 } else { 0.01 * (d0 / d1) }
	h0 = math.min(h0, span)
	if params.max_step > 0.0 {
		h0 = math.min(h0, params.max_step)
	}
	mut y1 := []f64{len: dim}
	for i in 0 .. dim {
		y1[i] = y0[i] + direction * h0 * f0[i]
	}
	if !finite_state(y1) {
		return math.max(1e-6, h0 * 0.1)
	}
	f1 := rk45_evaluate(f, t0 + direction * h0, y1, params.function_params, mut evaluation)
	if evaluation.status != .converged {
		return h0
	}
	mut d2_sq := 0.0
	for i in 0 .. dim {
		diff := (f1[i] - f0[i]) / scale[i]
		d2_sq += diff * diff
	}
	d2 := math.sqrt(d2_sq / f64(dim)) / h0
	max_d12 := math.max(d1, d2)
	h1 := if max_d12 <= 1e-15 {
		math.max(1e-6, h0 * 1e-3)
	} else {
		math.pow(0.01 / max_d12, 0.2)
	}
	mut initial := math.min(100.0 * h0, h1)
	if !finite_value(initial) || initial <= 0.0 {
		initial = span / 100.0
	}
	return math.min(initial, span)
}

fn rk45_pi_next_step(step_size f64, error_norm f64, prev_error f64, has_prev_error bool, step_rejected bool, max_step f64, span f64) f64 {
	max_factor := if step_rejected { 1.0 } else { 5.0 }
	mut factor := max_factor
	if error_norm > 0.0 {
		raw := if has_prev_error {
			0.9 * math.pow(1.0 / error_norm, 0.17) * math.pow(prev_error, 0.04)
		} else {
			0.9 * math.pow(1.0 / error_norm, 0.2)
		}
		factor = math.min(max_factor, math.max(0.2, raw))
	}
	mut next := step_size * factor
	if !finite_value(next) {
		next = span
	}
	next = math.min(next, span)
	if max_step > 0.0 {
		next = math.min(next, max_step)
	}
	return next
}

fn rk45_sample_initial_state(t f64, state []f64, mut evaluation RK45EvaluationState) {
	for evaluation.output_index < evaluation.output_times.len
		&& evaluation.output_times[evaluation.output_index] == t {
		evaluation.sampled_times << t
		evaluation.sampled_states << state.clone()
		evaluation.output_index++
	}
}

fn rk45_sample_interval(start f64, start_state []f64, end f64, end_state []f64, k1 []f64, k3 []f64, k4 []f64, k5 []f64, k6 []f64, k7 []f64, sample_end f64, mut evaluation RK45EvaluationState) {
	mut output_index := evaluation.output_index
	mut step_sample_times := []f64{}
	mut step_sample_states := [][]f64{}
	for output_index < evaluation.output_times.len {
		sample_time := evaluation.output_times[output_index]
		if (evaluation.direction > 0.0 && sample_time > sample_end)
			|| (evaluation.direction < 0.0 && sample_time < sample_end) {
			break
		}
		sampled_state := rk45_interpolate_state(start, start_state, end, end_state, k1, k3, k4,
			k5, k6, k7, sample_time)
		if !finite_state(sampled_state) {
			evaluation.status = .non_finite_estimate
			return
		}
		step_sample_times << sample_time
		step_sample_states << sampled_state
		output_index++
	}
	for sample_time in step_sample_times {
		evaluation.sampled_times << sample_time
	}
	for sampled_state in step_sample_states {
		evaluation.sampled_states << sampled_state
	}
	evaluation.output_index = output_index
}

fn rk45_interpolate_state(start f64, start_state []f64, end f64, end_state []f64, k1 []f64, k3 []f64, k4 []f64, k5 []f64, k6 []f64, k7 []f64, t f64) []f64 {
	if t == start {
		return start_state.clone()
	}
	if t == end {
		return end_state.clone()
	}
	h := end - start
	theta := (t - start) / h
	one_minus_theta := 1.0 - theta
	mut sampled_state := []f64{len: start_state.len}
	for i in 0 .. start_state.len {
		rcont1 := start_state[i]
		rcont2 := end_state[i] - start_state[i]
		rcont3 := h * k1[i] - rcont2
		rcont4 := 2.0 * rcont2 - h * (k1[i] + k7[i])
		rcont5 := h * (dp_d1 * k1[i] + dp_d3 * k3[i] + dp_d4 * k4[i] + dp_d5 * k5[i] +
			dp_d6 * k6[i] + dp_d7 * k7[i])
		sampled_state[i] = rcont1 + theta * (rcont2 + one_minus_theta * (rcont3 +
			theta * (rcont4 + one_minus_theta * rcont5)))
	}
	return sampled_state
}

fn rk45_localize_event(f ODEEventFunction, start f64, start_state []f64, end f64, end_state []f64, k1 []f64, k3 []f64, k4 []f64, k5 []f64, k6 []f64, k7 []f64, start_value f64, end_value f64, params []f64, mut evaluation RK45EvaluationState) EventLocation {
	if end_value == 0.0 {
		return EventLocation{
			t:     end
			state: end_state.clone()
		}
	}
	mut left := start
	mut right := end
	mut left_value := start_value
	mut right_value := end_value
	for {
		midpoint := left + (right - left) * 0.5
		if midpoint == left || midpoint == right {
			break
		}
		midpoint_state := rk45_interpolate_state(start, start_state, end, end_state, k1, k3,
			k4, k5, k6, k7, midpoint)
		if !finite_state(midpoint_state) {
			evaluation.status = .non_finite_estimate
			return EventLocation{
				t:     midpoint
				state: midpoint_state
			}
		}
		midpoint_value := rk45_evaluate_event(f, midpoint, midpoint_state, params, mut evaluation)
		if evaluation.status != .converged || midpoint_value == 0.0 {
			return EventLocation{
				t:     midpoint
				state: midpoint_state
			}
		}
		if (left_value < 0.0 && midpoint_value < 0.0)
			|| (left_value > 0.0 && midpoint_value > 0.0) {
			left = midpoint
			left_value = midpoint_value
		} else {
			right = midpoint
			right_value = midpoint_value
		}
	}
	if math.abs(left_value) <= math.abs(right_value) {
		return EventLocation{
			t:     left
			state: rk45_interpolate_state(start, start_state, end, end_state, k1, k3, k4, k5,
				k6, k7, left)
		}
	}
	return EventLocation{
		t:     right
		state: rk45_interpolate_state(start, start_state, end, end_state, k1, k3, k4, k5, k6,
			k7, right)
	}
}

fn rk45_evaluate(f ODEFunction, t f64, state []f64, params []f64, mut evaluation RK45EvaluationState) []f64 {
	if evaluation.calls + evaluation.event_calls >= evaluation.limit {
		evaluation.status = .max_evaluations
		return []f64{}
	}
	values := f(t, state, params)
	evaluation.calls++
	if values.len != state.len {
		evaluation.status = .invalid_function_output
		return []f64{}
	}
	for value in values {
		if !finite_value(value) {
			evaluation.status = .non_finite_function_value
			return []f64{}
		}
	}
	return values
}

fn rk45_evaluate_event(f ODEEventFunction, t f64, state []f64, params []f64, mut evaluation RK45EvaluationState) f64 {
	if evaluation.calls + evaluation.event_calls >= evaluation.limit {
		evaluation.status = .max_evaluations
		return 0.0
	}
	value := f(t, state.clone(), params)
	evaluation.event_calls++
	if !finite_value(value) {
		evaluation.status = .non_finite_event_value
	}
	return value
}

fn rk45_result(t f64, state []f64, error_norm f64, evaluation RK45EvaluationState, n_steps int, n_accepted int, n_rejected int, status RK45Status) RK45Result {
	return RK45Result{
		t:              t
		state:          state.clone()
		sampled_times:  evaluation.sampled_times.clone()
		sampled_states: evaluation.sampled_states.clone()
		error_norm:     error_norm
		n_calls:        evaluation.calls
		n_event_calls:  evaluation.event_calls
		n_steps:        n_steps
		n_accepted:     n_accepted
		n_rejected:     n_rejected
		status:         status
	}
}
