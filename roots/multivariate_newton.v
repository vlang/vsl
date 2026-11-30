module roots

import math
import vsl.errors

// MultivariateSystemFn computes a square residual vector r(x). A root is a
// point where every component of r is zero.
pub type MultivariateSystemFn = fn (x []f64) []f64

// NewtonSystemStatus reports why a multivariate Newton solve stopped.
pub enum NewtonSystemStatus {
	converged
	max_iterations
	max_evaluations
	singular_jacobian
	non_finite_value
	precision_limit
	invalid_function_output
}

// NewtonSystemParams configures the safeguarded multivariate Newton solver.
@[params]
pub struct NewtonSystemParams {
pub:
	initial_state []f64 @[required]
	abs_tol       f64 = 1e-10
	rel_tol       f64 = 1e-8
	step_tol      f64 = 1e-12
	max_iter      int = 100
	max_evals     int = 10000
}

// NewtonSystemResult contains the root estimate and its convergence diagnostics.
pub struct NewtonSystemResult {
pub:
	x             []f64
	residual_norm f64
	iterations    int
	evaluations   int
	status        NewtonSystemStatus
}

// MultivariateNewton holds a square residual callback and its solver settings,
// following the struct-based shape used by BFGS and NelderMead.
pub struct MultivariateNewton {
pub:
	f MultivariateSystemFn @[required]
pub mut:
	params NewtonSystemParams
}

// MultivariateNewton.new creates a solver with default settings; set
// params.initial_state before calling solve, or use new_with_params.
pub fn MultivariateNewton.new(f MultivariateSystemFn) &MultivariateNewton {
	return &MultivariateNewton{
		f:      f
		params: NewtonSystemParams{ initial_state: []f64{} }
	}
}

// MultivariateNewton.new_with_params creates a fully configured solver.
pub fn MultivariateNewton.new_with_params(f MultivariateSystemFn, params NewtonSystemParams) &MultivariateNewton {
	return &MultivariateNewton{ f: f, params: params }
}

// solve runs the configured solver and returns its termination diagnostics.
pub fn (mut solver MultivariateNewton) solve() !NewtonSystemResult {
	return solve_multivariate_newton(solver.f, solver.params)
}

fn system_norm(values []f64) f64 {
	mut scale := 0.0
	for value in values {
		scale = math.max(scale, math.abs(value))
	}
	if scale == 0.0 {
		return 0.0
	}
	mut total := 0.0
	for value in values {
		ratio := value / scale
		total += ratio * ratio
	}
	return scale * math.sqrt(total)
}

struct SystemEvaluation {
mut:
	calls  int
	status NewtonSystemStatus
	limit  int
	ok     bool
}

fn evaluate_system(f MultivariateSystemFn, x []f64, mut eval SystemEvaluation) []f64 {
	if eval.calls >= eval.limit {
		eval.ok = false
		eval.status = .max_evaluations
		return []
	}
	eval.calls++
	result := f(x.clone())
	if result.len != x.len {
		eval.ok = false
		eval.status = .invalid_function_output
		return []
	}
	for value in result {
		if !finite_value(value) {
			eval.ok = false
			eval.status = .non_finite_value
			return []
		}
	}
	eval.ok = true
	return result
}

enum LinearSolveStatus {
	ok
	singular
	non_finite
}

fn solve_linear_system(matrix [][]f64, rhs []f64) ([]f64, LinearSolveStatus) {
	for row in matrix {
		for value in row {
			if !finite_value(value) {
				return []f64{}, .non_finite
			}
		}
	}
	for value in rhs {
		if !finite_value(value) {
			return []f64{}, .non_finite
		}
	}
	n := rhs.len
	mut a := matrix.clone()
	mut b := rhs.clone()
	for column in 0 .. n {
		mut pivot := column
		for row in column + 1 .. n {
			if math.abs(a[row][column]) > math.abs(a[pivot][column]) {
				pivot = row
			}
		}
		if !finite_value(a[pivot][column]) {
			return []f64{}, .non_finite
		}
		if math.abs(a[pivot][column]) < 1e-280 {
			return []f64{}, .singular
		}
		if pivot != column {
			tmp_row := a[pivot]
			a[pivot] = a[column]
			a[column] = tmp_row
			tmp_value := b[pivot]
			b[pivot] = b[column]
			b[column] = tmp_value
		}
		for row in column + 1 .. n {
			factor := a[row][column] / a[column][column]
			if !finite_value(factor) {
				return []f64{}, .non_finite
			}
			a[row][column] = 0.0
			for j in column + 1 .. n {
				a[row][j] -= factor * a[column][j]
				if !finite_value(a[row][j]) {
					return []f64{}, .non_finite
				}
			}
			b[row] -= factor * b[column]
			if !finite_value(b[row]) {
				return []f64{}, .non_finite
			}
		}
	}
	mut solution := []f64{len: n}
	for i := n - 1; i >= 0; i-- {
		mut total := b[i]
		for j in i + 1 .. n {
			total -= a[i][j] * solution[j]
		}
		if !finite_value(total) {
			return []f64{}, .non_finite
		}
		solution[i] = total / a[i][i]
		if !finite_value(solution[i]) {
			return []f64{}, .non_finite
		}
	}
	return solution, .ok
}

fn newton_result(x []f64, residual []f64, iterations int, eval SystemEvaluation, status NewtonSystemStatus) NewtonSystemResult {
	return NewtonSystemResult{
		x:             x.clone()
		residual_norm: system_norm(residual)
		iterations:    iterations
		evaluations:   eval.calls
		status:        status
	}
}

// solve_multivariate_newton finds a root of a square nonlinear system using a
// finite-difference Jacobian, a pivoted linear solve, and backtracking on the
// residual norm. It reports bounded-iteration and callback diagnostics.
pub fn solve_multivariate_newton(f MultivariateSystemFn, params NewtonSystemParams) !NewtonSystemResult {
	if params.initial_state.len == 0 || !finite_value(params.abs_tol)
		|| !finite_value(params.rel_tol) || !finite_value(params.step_tol)
		|| params.abs_tol < 0.0 || params.rel_tol < 0.0 || params.step_tol < 0.0
		|| (params.abs_tol == 0.0 && params.rel_tol == 0.0)
		|| params.max_iter < 1 || params.max_evals < 1 {
		return errors.error('invalid multivariate Newton parameters', .einval)
	}
	for value in params.initial_state {
		if !finite_value(value) {
			return errors.error('multivariate Newton initial state must be finite', .einval)
		}
	}
	n := params.initial_state.len
	mut eval := SystemEvaluation{ limit: params.max_evals }
	mut x := params.initial_state.clone()
	mut residual := evaluate_system(f, x, mut eval)
	if !eval.ok {
		return newton_result(x, [], 0, eval, eval.status)
	}
	mut norm := system_norm(residual)
	initial_norm := norm
	if norm <= params.abs_tol + params.rel_tol * initial_norm {
		return newton_result(x, residual, 0, eval, .converged)
	}

	for iteration in 1 .. params.max_iter + 1 {
		mut jacobian := [][]f64{len: n, init: []f64{len: n}}
		for column in 0 .. n {
			perturbation := 1.4901161193847656e-8 * math.max(1.0, math.abs(x[column]))
			mut shifted := x.clone()
			shifted[column] += perturbation
			if !finite_value(shifted[column]) {
				return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
			}
			perturbed := evaluate_system(f, shifted, mut eval)
			if !eval.ok {
				return newton_result(x, residual, iteration - 1, eval, eval.status)
			}
			for row in 0 .. n {
				jacobian[row][column] = (perturbed[row] - residual[row]) / perturbation
				if !finite_value(jacobian[row][column]) {
					return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
				}
			}
		}
		mut negative_residual := []f64{len: n}
		for i in 0 .. n {
			negative_residual[i] = -residual[i]
		}
		step, solve_status := solve_linear_system(jacobian, negative_residual)
		if solve_status == .singular {
			return newton_result(x, residual, iteration - 1, eval, .singular_jacobian)
		}
		if solve_status == .non_finite {
			return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
		}
		for value in step {
			if !finite_value(value) {
				return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
			}
		}

		mut accepted := false
		mut factor := 1.0
		for _ in 0 .. 40 {
			mut candidate := []f64{len: n}
			for i in 0 .. n {
				candidate[i] = x[i] + factor * step[i]
				if !finite_value(candidate[i]) {
					return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
				}
			}
			candidate_residual := evaluate_system(f, candidate, mut eval)
			if !eval.ok {
				return newton_result(x, residual, iteration - 1, eval, eval.status)
			}
			candidate_norm := system_norm(candidate_residual)
			if !finite_value(candidate_norm) {
				return newton_result(x, residual, iteration - 1, eval, .non_finite_value)
			}
			if candidate_norm <= norm * (1.0 - 1e-4 * factor) || candidate_norm < params.abs_tol {
				x = candidate.clone()
				residual = candidate_residual.clone()
				norm = candidate_norm
				accepted = true
				break
			}
			factor *= 0.5
			if factor < 1e-12 {
				break
			}
		}
		if !accepted {
			return newton_result(x, residual, iteration - 1, eval, .precision_limit)
		}
		step_norm := system_norm(step) * factor
		if !finite_value(step_norm) {
			return newton_result(x, residual, iteration, eval, .non_finite_value)
		}
		if norm <= params.abs_tol + params.rel_tol * initial_norm {
			return newton_result(x, residual, iteration, eval, .converged)
		}
		if step_norm <= params.step_tol {
			return newton_result(x, residual, iteration, eval, .precision_limit)
		}
	}
	return newton_result(x, residual, params.max_iter, eval, .max_iterations)
}
