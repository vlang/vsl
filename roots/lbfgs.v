module roots

import math
import vsl.errors
import vsl.func

// LBFGSStatus reports why the limited-memory BFGS optimizer stopped.
pub enum LBFGSStatus {
	converged
	max_iterations
	max_evaluations
	line_search_failed
	non_finite_function_value
	invalid_gradient
	precision_limit
}

// LBFGSParams configures a limited-memory BFGS (L-BFGS) minimization.
@[params]
pub struct LBFGSParams {
pub:
	x0             []f64
	m              int  = 10
	gradient_tol   f64  = 1e-6
	step_tol       f64  = 1e-12
	initial_step   f64  = 1.0
	n_max          int  = 1000
	max_evals      int  = 10000
	max_linesearch int  = 40
	c1             f64  = 1e-4
	c2             f64  = 0.9
	use_wolfe      bool = true
}

// LBFGSResult contains the best accepted point and convergence diagnostics.
pub struct LBFGSResult {
pub:
	x             []f64
	fx            f64
	gradient_norm f64
	n_calls       int
	n_grad_calls  int
	n_iter        int
	status        LBFGSStatus
}

// LBFGS minimizes a differentiable scalar objective over a high-dimensional
// input using O(m*n) memory via two-loop recursion.
pub struct LBFGS {
pub:
	f        func.FnND              @[required]
	gradient MultivariateGradientFn @[required]
pub mut:
	x0             []f64
	m              int
	gradient_tol   f64
	step_tol       f64
	initial_step   f64
	n_max          int
	max_evals      int
	max_linesearch int
	c1             f64
	c2             f64
	use_wolfe      bool
	n_calls        int
	n_grad_calls   int
	n_iter         int
mut:
	gradient_params []f64
}

// LBFGS.new creates an L-BFGS optimizer with default history size (m=10),
// tolerances, and limits. Set x0 before calling solve, or use new_with_params.
pub fn LBFGS.new(f func.FnND, gradient MultivariateGradientFn) &LBFGS {
	return LBFGS.new_with_params(f, gradient, LBFGSParams{})
}

// LBFGS.new_with_params creates a configured L-BFGS optimizer.
pub fn LBFGS.new_with_params(f func.FnND, gradient MultivariateGradientFn, params LBFGSParams) &LBFGS {
	return &LBFGS{
		f:               f
		gradient:        gradient
		gradient_params: f.parameters()
		x0:              params.x0.clone()
		m:               params.m
		gradient_tol:    params.gradient_tol
		step_tol:        params.step_tol
		initial_step:    params.initial_step
		n_max:           params.n_max
		max_evals:       params.max_evals
		max_linesearch:  params.max_linesearch
		c1:              params.c1
		c2:              params.c2
		use_wolfe:       params.use_wolfe
	}
}

fn (mut solver LBFGS) evaluate(x []f64) !f64 {
	value := solver.f.safe_eval(x) or {
		solver.n_calls++
		return err
	}
	solver.n_calls++
	return value
}

fn (mut solver LBFGS) evaluate_gradient(x []f64) ([]f64, f64, bool) {
	gradient := solver.gradient(x, solver.gradient_params.clone())
	solver.n_grad_calls++
	if gradient.len != x.len || !bfgs_finite_vector(gradient) {
		return []f64{}, math.inf(1), false
	}
	norm := bfgs_norm(gradient)
	if !bfgs_finite(norm) {
		return []f64{}, math.inf(1), false
	}
	return gradient, norm, true
}

fn (solver LBFGS) result(x []f64, fx f64, gradient_norm f64, status LBFGSStatus) LBFGSResult {
	return LBFGSResult{
		x:             x.clone()
		fx:            fx
		gradient_norm: gradient_norm
		n_calls:       solver.n_calls
		n_grad_calls:  solver.n_grad_calls
		n_iter:        solver.n_iter
		status:        status
	}
}

struct LBFGSLineSearchStep {
	accepted      bool
	x             []f64
	fx            f64
	gradient      []f64
	gradient_norm f64
	status        LBFGSStatus
}

struct LBFGSHistory {
	capacity int
mut:
	s     [][]f64
	y     [][]f64
	rho   []f64
	gamma f64 = 1.0
	start int
	count int
}

fn new_lbfgs_history(capacity int) LBFGSHistory {
	return LBFGSHistory{
		capacity: capacity
		s:        [][]f64{len: capacity}
		y:        [][]f64{len: capacity}
		rho:      []f64{len: capacity}
		gamma:    1.0
	}
}

fn (mut hist LBFGSHistory) clear() {
	hist.start = 0
	hist.count = 0
	hist.gamma = 1.0
}

fn (mut hist LBFGSHistory) push(s_vec []f64, y_vec []f64) {
	ys := bfgs_dot(y_vec, s_vec)
	if !bfgs_finite(ys) || ys <= 0.0 {
		return
	}
	yy := bfgs_dot(y_vec, y_vec)
	ss := bfgs_dot(s_vec, s_vec)
	if !bfgs_finite(yy) || !bfgs_finite(ss) || yy <= 0.0 || ss <= 0.0 {
		return
	}
	norm_product := math.sqrt(ss) * math.sqrt(yy)
	if !bfgs_finite(norm_product) || ys <= 1e-12 * norm_product {
		return
	}
	idx := (hist.start + hist.count) % hist.capacity
	if hist.count < hist.capacity {
		hist.count++
	} else {
		hist.start = (hist.start + 1) % hist.capacity
	}
	hist.s[idx] = s_vec.clone()
	hist.y[idx] = y_vec.clone()
	hist.rho[idx] = 1.0 / ys
	hist.gamma = ys / yy
}

fn (hist &LBFGSHistory) compute_direction(gradient []f64) []f64 {
	dim := gradient.len
	mut q := gradient.clone()
	if hist.count == 0 {
		for i in 0 .. dim {
			q[i] = -q[i]
		}
		return q
	}
	mut alphas := []f64{len: hist.count}
	// Backward pass (most recent to oldest).
	for offset := hist.count - 1; offset >= 0; offset-- {
		idx := (hist.start + offset) % hist.capacity
		a := hist.rho[idx] * bfgs_dot(hist.s[idx], q)
		alphas[offset] = a
		y_vec := hist.y[idx]
		for i in 0 .. dim {
			q[i] -= a * y_vec[i]
		}
	}
	// Scale initial Hessian approximation H0 = gamma * I.
	for i in 0 .. dim {
		q[i] *= hist.gamma
	}
	// Forward pass (oldest to most recent).
	for offset in 0 .. hist.count {
		idx := (hist.start + offset) % hist.capacity
		beta := hist.rho[idx] * bfgs_dot(hist.y[idx], q)
		diff := alphas[offset] - beta
		s_vec := hist.s[idx]
		for i in 0 .. dim {
			q[i] += diff * s_vec[i]
		}
	}
	for i in 0 .. dim {
		q[i] = -q[i]
	}
	return q
}

fn (mut solver LBFGS) armijo_line_search(x []f64, fx f64, direction []f64, dg0 f64, initial_step f64) LBFGSLineSearchStep {
	mut saw_no_progress := false
	mut trial_evaluations := 0
	mut step := initial_step
	for _ in 0 .. solver.max_linesearch {
		if solver.n_calls >= solver.max_evals {
			return LBFGSLineSearchStep{
				status: .max_evaluations
			}
		}
		candidate := bfgs_add_scaled(x, direction, step)
		if !bfgs_finite_vector(candidate) {
			step *= 0.5
			continue
		}
		if candidate == x {
			saw_no_progress = true
			step *= 0.5
			continue
		}
		candidate_value := solver.evaluate(candidate) or {
			trial_evaluations++
			step *= 0.5
			continue
		}
		trial_evaluations++
		if candidate_value < fx && candidate_value <= fx + solver.c1 * step * dg0 {
			grad, gnorm, ok := solver.evaluate_gradient(candidate)
			if !ok {
				return LBFGSLineSearchStep{
					x:      candidate
					fx:     candidate_value
					status: .invalid_gradient
				}
			}
			return LBFGSLineSearchStep{
				accepted:      true
				x:             candidate
				fx:            candidate_value
				gradient:      grad
				gradient_norm: gnorm
				status:        .converged
			}
		}
		step *= 0.5
	}
	mut status := LBFGSStatus.line_search_failed
	if solver.n_calls >= solver.max_evals {
		status = .max_evaluations
	} else if saw_no_progress && trial_evaluations == 0 {
		status = .precision_limit
	}
	return LBFGSLineSearchStep{
		status: status
	}
}

fn lbfgs_safeguarded_interp(a_lo f64, a_hi f64, phi_lo f64, phi_hi f64, dg_lo f64) f64 {
	lo := math.min(a_lo, a_hi)
	hi := math.max(a_lo, a_hi)
	width := hi - lo
	delta := a_hi - a_lo
	mut candidate := 0.5 * (a_lo + a_hi)
	denom := 2.0 * (phi_hi - phi_lo - dg_lo * delta)
	if bfgs_finite(denom) && math.abs(denom) > 1e-30 {
		quad := a_lo - (dg_lo * delta * delta) / denom
		margin := 0.1 * width
		if bfgs_finite(quad) && quad >= lo + margin && quad <= hi - margin {
			candidate = quad
		}
	}
	return candidate
}

fn (mut solver LBFGS) wolfe_zoom(x []f64, fx f64, direction []f64, dg0 f64, a_lo_init f64, a_hi_init f64, phi_lo_init f64, phi_hi_init f64, dg_lo_init f64, best_x_init []f64, best_g_init []f64, best_gnorm_init f64, has_best_init bool, remaining_budget int) LBFGSLineSearchStep {
	mut a_lo := a_lo_init
	mut a_hi := a_hi_init
	mut phi_lo := phi_lo_init
	mut phi_hi := phi_hi_init
	mut dg_lo := dg_lo_init
	mut best_x := best_x_init.clone()
	mut best_fx := phi_lo_init
	mut best_g := best_g_init.clone()
	mut best_gnorm := best_gnorm_init
	mut has_best := has_best_init

	for _ in 0 .. remaining_budget {
		if solver.n_calls >= solver.max_evals {
			if has_best && best_fx < fx {
				return LBFGSLineSearchStep{
					accepted:      true
					x:             best_x
					fx:            best_fx
					gradient:      best_g
					gradient_norm: best_gnorm
					status:        .converged
				}
			}
			return LBFGSLineSearchStep{
				status: .max_evaluations
			}
		}
		if math.abs(a_hi - a_lo) <= 1e-15 * math.max(1.0, math.abs(a_lo)) {
			break
		}
		a_j := lbfgs_safeguarded_interp(a_lo, a_hi, phi_lo, phi_hi, dg_lo)
		x_j := bfgs_add_scaled(x, direction, a_j)
		if !bfgs_finite_vector(x_j) || x_j == x {
			a_hi = a_j
			phi_hi = math.inf(1)
			continue
		}
		phi_j := solver.evaluate(x_j) or {
			a_hi = a_j
			phi_hi = math.inf(1)
			continue
		}
		if phi_j > fx + solver.c1 * a_j * dg0 || (a_lo > 0.0 && phi_j >= phi_lo) {
			a_hi = a_j
			phi_hi = phi_j
		} else {
			g_j, g_j_norm, ok := solver.evaluate_gradient(x_j)
			if !ok {
				return LBFGSLineSearchStep{
					x:      x_j
					fx:     phi_j
					status: .invalid_gradient
				}
			}
			dg_j := bfgs_dot(g_j, direction)
			if phi_j < fx && (!has_best || phi_j < best_fx) {
				best_x = x_j.clone()
				best_fx = phi_j
				best_g = g_j.clone()
				best_gnorm = g_j_norm
				has_best = true
			}
			if math.abs(dg_j) <= -solver.c2 * dg0 {
				return LBFGSLineSearchStep{
					accepted:      true
					x:             x_j
					fx:            phi_j
					gradient:      g_j
					gradient_norm: g_j_norm
					status:        .converged
				}
			}
			if dg_j * (a_hi - a_lo) >= 0.0 {
				a_hi = a_lo
				phi_hi = phi_lo
			}
			a_lo = a_j
			phi_lo = phi_j
			dg_lo = dg_j
		}
	}
	if has_best && best_fx < fx {
		return LBFGSLineSearchStep{
			accepted:      true
			x:             best_x
			fx:            best_fx
			gradient:      best_g
			gradient_norm: best_gnorm
			status:        .converged
		}
	}
	return LBFGSLineSearchStep{
		status: .line_search_failed
	}
}

fn (mut solver LBFGS) wolfe_line_search(x []f64, fx f64, direction []f64, dg0 f64, initial_step f64) LBFGSLineSearchStep {
	mut alpha_prev := 0.0
	mut phi_prev := fx
	mut dg_prev := dg0
	mut alpha := initial_step
	mut saw_no_progress := false
	mut trial_evaluations := 0
	mut best_x := []f64{}
	mut best_g := []f64{}
	mut best_gnorm := 0.0
	mut has_best := false

	for step_idx in 0 .. solver.max_linesearch {
		if solver.n_calls >= solver.max_evals {
			return LBFGSLineSearchStep{
				status: .max_evaluations
			}
		}
		candidate := bfgs_add_scaled(x, direction, alpha)
		if !bfgs_finite_vector(candidate) {
			alpha *= 0.5
			continue
		}
		if candidate == x {
			saw_no_progress = true
			alpha *= 0.5
			continue
		}
		phi_a := solver.evaluate(candidate) or {
			trial_evaluations++
			alpha *= 0.5
			continue
		}
		trial_evaluations++
		if phi_a > fx + solver.c1 * alpha * dg0 || (alpha_prev > 0.0 && phi_a >= phi_prev) {
			return solver.wolfe_zoom(x, fx, direction, dg0, alpha_prev, alpha, phi_prev,
				phi_a, dg_prev, best_x, best_g, best_gnorm, has_best, solver.max_linesearch - step_idx)
		}
		g_a, g_a_norm, ok := solver.evaluate_gradient(candidate)
		if !ok {
			return LBFGSLineSearchStep{
				x:      candidate
				fx:     phi_a
				status: .invalid_gradient
			}
		}
		dg_a := bfgs_dot(g_a, direction)
		if phi_a < fx {
			best_x = candidate.clone()
			best_g = g_a.clone()
			best_gnorm = g_a_norm
			has_best = true
		}
		if math.abs(dg_a) <= -solver.c2 * dg0 {
			return LBFGSLineSearchStep{
				accepted:      true
				x:             candidate
				fx:            phi_a
				gradient:      g_a
				gradient_norm: g_a_norm
				status:        .converged
			}
		}
		if dg_a >= 0.0 {
			return solver.wolfe_zoom(x, fx, direction, dg0, alpha, alpha_prev, phi_a,
				phi_prev, dg_a, best_x, best_g, best_gnorm, has_best, solver.max_linesearch - step_idx)
		}
		alpha_prev = alpha
		phi_prev = phi_a
		dg_prev = dg_a
		alpha = math.min(alpha * 2.0, 1e6)
	}
	if has_best && phi_prev < fx {
		return LBFGSLineSearchStep{
			accepted:      true
			x:             best_x
			fx:            phi_prev
			gradient:      best_g
			gradient_norm: best_gnorm
			status:        .converged
		}
	}
	mut status := LBFGSStatus.line_search_failed
	if solver.n_calls >= solver.max_evals {
		status = .max_evaluations
	} else if saw_no_progress && trial_evaluations == 0 {
		status = .precision_limit
	}
	return LBFGSLineSearchStep{
		status: status
	}
}

// solve minimizes the objective using L-BFGS with two-loop recursion and a
// strong Wolfe (or Armijo backtracking) line search.
pub fn (mut solver LBFGS) solve() !LBFGSResult {
	solver.n_calls = 0
	solver.n_grad_calls = 0
	solver.n_iter = 0
	dimensions := solver.x0.len
	if dimensions == 0 || solver.m <= 0 || !bfgs_finite(solver.gradient_tol)
		|| solver.gradient_tol <= 0.0 || !bfgs_finite(solver.step_tol) || solver.step_tol < 0.0
		|| !bfgs_finite(solver.initial_step) || solver.initial_step <= 0.0 || solver.n_max <= 0
		|| solver.max_evals < 1 || solver.max_linesearch <= 0 || !bfgs_finite(solver.c1)
		|| !bfgs_finite(solver.c2) || solver.c1 <= 0.0 || solver.c1 >= solver.c2
		|| solver.c2 >= 1.0 {
		return errors.error('invalid LBFGS parameters', .einval)
	}
	if !bfgs_finite_vector(solver.x0) {
		return errors.error('LBFGS initial point must be finite', .einval)
	}

	mut x := solver.x0.clone()
	mut fx := solver.evaluate(x) or {
		return solver.result(x, math.nan(), math.inf(1), .non_finite_function_value)
	}
	mut gradient, mut gradient_norm, valid_gradient := solver.evaluate_gradient(x)
	if !valid_gradient {
		return solver.result(x, fx, math.inf(1), .invalid_gradient)
	}
	if gradient_norm <= solver.gradient_tol {
		return solver.result(x, fx, gradient_norm, .converged)
	}

	mut history := new_lbfgs_history(solver.m)
	mut s := []f64{len: dimensions}
	mut y := []f64{len: dimensions}

	for solver.n_iter < solver.n_max {
		mut direction := history.compute_direction(gradient)
		mut directional_derivative := bfgs_dot(gradient, direction)
		if !bfgs_finite_vector(direction) || !bfgs_finite(directional_derivative)
			|| directional_derivative >= 0.0 {
			history.clear()
			for i in 0 .. dimensions {
				direction[i] = -gradient[i]
			}
			directional_derivative = -bfgs_dot(gradient, gradient)
		}
		if !bfgs_finite(directional_derivative) || directional_derivative >= 0.0 {
			return solver.result(x, fx, gradient_norm, .precision_limit)
		}

		step0 := if history.count == 0 && gradient_norm > 1.0 {
			math.min(solver.initial_step, 1.0 / gradient_norm)
		} else {
			solver.initial_step
		}
		ls := if solver.use_wolfe {
			solver.wolfe_line_search(x, fx, direction, directional_derivative, step0)
		} else {
			solver.armijo_line_search(x, fx, direction, directional_derivative, step0)
		}
		if !ls.accepted {
			if ls.status == .invalid_gradient {
				return solver.result(ls.x, ls.fx, math.inf(1), .invalid_gradient)
			}
			return solver.result(x, fx, gradient_norm, ls.status)
		}

		for i in 0 .. dimensions {
			s[i] = ls.x[i] - x[i]
			y[i] = ls.gradient[i] - gradient[i]
		}
		step_norm := bfgs_norm(s)
		history.push(s, y)

		x = ls.x.clone()
		fx = ls.fx
		gradient = ls.gradient.clone()
		gradient_norm = ls.gradient_norm
		solver.n_iter++

		if gradient_norm <= solver.gradient_tol {
			return solver.result(x, fx, gradient_norm, .converged)
		}
		if solver.step_tol > 0.0 && step_norm <= solver.step_tol * math.max(1.0, bfgs_norm(x)) {
			return solver.result(x, fx, gradient_norm, .converged)
		}
	}
	return solver.result(x, fx, gradient_norm, .max_iterations)
}
