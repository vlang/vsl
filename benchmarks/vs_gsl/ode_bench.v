// ODE solves: VSL side of the SciPy / GSL comparison (vlang-science/vsl#529).
//
// Usage: ode_bench [lotka_volterra|stiff_linear|all]
//
// lotka_volterra: y1' = 1.5 y1 - y1 y2, y2' = y1 y2 - 3 y2, y(0) = (10, 5), t in [0, 10],
//   solve_rk23 with abs_tol 1e-9 and rel_tol 1e-6 (non-stiff).
// stiff_linear: y' = -1000 (y - cos t) - sin t, y(0) = 0, t in [0, 1], solve_implicit_euler
//   with abs_tol 1e-6 and rel_tol 1e-4 (stiff; exact solution cos t).
//
// Both solves must finish with a converged status before they are timed. The final state,
// the derivative-call count and the step counts are reported.
module main

import math
import os
import time
import vsl.benchmarks.util as bu
import vsl.ode

const suite = 'ode'
const warmups = 3

fn now_ms() f64 {
	return f64(time.sys_mono_now()) / 1_000_000.0
}

fn lotka_volterra(_ f64, y []f64, _ []f64) []f64 {
	return [1.5 * y[0] - y[0] * y[1], y[0] * y[1] - 3.0 * y[1]]
}

fn stiff_linear(t f64, y []f64, _ []f64) []f64 {
	return [-1000.0 * (y[0] - math.cos(t)) - math.sin(t)]
}

fn main() {
	which := if os.args.len > 1 { os.args[1] } else { 'all' }
	if which in ['lotka_volterra', 'all'] {
		bench_lotka()
	}
	if which in ['stiff_linear', 'all'] {
		bench_stiff()
	}
}

fn lotka_params() ode.RK23Params {
	return ode.RK23Params{
		t_start:       0.0
		t_end:         10.0
		initial_state: [10.0, 5.0]
		abs_tol:       1e-9
		rel_tol:       1e-6
	}
}

fn bench_lotka() {
	case_id := 'ode_lotka_volterra_rk23'
	res := ode.solve_rk23(lotka_volterra, lotka_params()) or {
		bu.skipped_record(suite, case_id, 'vsl', 'solve_rk23 failed: ${err}').emit()
		return
	}
	if res.status != .converged {
		mut r := bu.new_record(suite, case_id, 'vsl')
		r.set_str('status', 'fail')
		r.set_str('fail_reason', 'solve_rk23 status ${res.status}')
		r.emit()
		return
	}
	reps := 200
	for _ in 0 .. warmups {
		_ = ode.solve_rk23(lotka_volterra, lotka_params()) or { return }
	}
	mut samples := []f64{cap: reps}
	for _ in 0 .. reps {
		t0 := now_ms()
		_ = ode.solve_rk23(lotka_volterra, lotka_params()) or { return }
		samples << now_ms() - t0
	}
	mut r := bu.new_record(suite, case_id, 'vsl')
	r.set_str('op', 'solve_rk23 (Bogacki-Shampine 3(2)), rtol 1e-6, atol 1e-9')
	r.set_str('dtype', 'f64')
	r.set_str('device', 'cpu')
	r.set_str('backend', 'pure-v')
	r.set_str('shape', 'Lotka-Volterra, t in [0, 10]')
	r.set_str('threads', '1')
	r.set_num('warmups', f64(warmups))
	r.set_num('repetitions', f64(reps))
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('n_calls', f64(res.n_calls))
	r.set_num('n_accepted', f64(res.n_accepted))
	r.set_num('n_rejected', f64(res.n_rejected))
	r.set_num('converged', 1.0)
	r.set_vec('check_final_state', res.state)
	r.set_num('check_tol_abs', 1e-3)
	r.set_num('check_tol_rel', 1e-4)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}

fn stiff_params() ode.ImplicitEulerParams {
	return ode.ImplicitEulerParams{
		t_start:       0.0
		t_end:         1.0
		initial_state: [f64(0.0)]
		initial_step:  0.1
		max_step:      1.0
		abs_tol:       1e-6
		rel_tol:       1e-4
	}
}

fn bench_stiff() {
	case_id := 'ode_stiff_linear_implicit_euler'
	res := ode.solve_implicit_euler(stiff_linear, stiff_params()) or {
		bu.skipped_record(suite, case_id, 'vsl', 'solve_implicit_euler failed: ${err}').emit()
		return
	}
	if res.status != .converged {
		mut r := bu.new_record(suite, case_id, 'vsl')
		r.set_str('status', 'fail')
		r.set_str('fail_reason', 'solve_implicit_euler status ${res.status}')
		r.emit()
		return
	}
	reps := 200
	for _ in 0 .. warmups {
		_ = ode.solve_implicit_euler(stiff_linear, stiff_params()) or { return }
	}
	mut samples := []f64{cap: reps}
	for _ in 0 .. reps {
		t0 := now_ms()
		_ = ode.solve_implicit_euler(stiff_linear, stiff_params()) or { return }
		samples << now_ms() - t0
	}
	mut r := bu.new_record(suite, case_id, 'vsl')
	r.set_str('op', 'solve_implicit_euler (adaptive, first order), rtol 1e-4, atol 1e-6')
	r.set_str('dtype', 'f64')
	r.set_str('device', 'cpu')
	r.set_str('backend', 'pure-v')
	r.set_str('shape', "y' = -1000 (y - cos t) - sin t, t in [0, 1]")
	r.set_str('threads', '1')
	r.set_num('warmups', f64(warmups))
	r.set_num('repetitions', f64(reps))
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('n_calls', f64(res.n_calls))
	r.set_num('n_accepted', f64(res.n_accepted))
	r.set_num('n_rejected', f64(res.n_rejected))
	r.set_num('converged', 1.0)
	r.set_vec('check_final_state', res.state)
	r.set_num('check_tol_abs', 1e-3)
	r.set_num('check_tol_rel', 0.0)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}
