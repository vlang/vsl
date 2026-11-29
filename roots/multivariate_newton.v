module roots

import math
import vsl.errors

// MultivariateSystemFn computes a square residual vector r(x). A root is a
// point where every component of r is zero.
pub type MultivariateSystemFn = fn (x []f64) []f64

pub enum NewtonSystemStatus {
	converged
	max_iterations
	max_evaluations
	singular_jacobian
	non_finite_value
	precision_limit
	invalid_function_output
}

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

pub struct NewtonSystemResult {
pub:
	x             []f64
	residual_norm f64
	iterations    int
	evaluations   int
	status        NewtonSystemStatus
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
}

fn evaluate_system(f MultivariateSystemFn, x []f64, mut eval SystemEvaluation) []f64 {
	if eval.calls >= eval.limit {
		eval.status = .max_evaluations
		return []
	}
	eval.calls++
	result := f(x.clone())
	if result.len != x.len {
		eval.status = .invalid_function_output
		return []
	}
	for value in result {
		if math.is_nan(value) || math.is_inf(value, 0) {
			eval.status = .non_finite_value
			return []
		}
	}
	return result
}

fn solve_linear_system(matrix [][]f64, rhs []f64) ![]f64 {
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
		if math.abs(a[pivot][column]) < 1e-280 {
			return error('Newton system Jacobian is singular')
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
			a[row][column] = 0.0
			for j in column + 1 .. n {
				a[row][j] -= factor * a[column][j]
			}
			b[row] -= factor * b[column]
		}
	}
	mut solution := []f64{len: n}
	for i := n - 1; i >= 0; i-- {
		mut total := b[i]
		for j in i + 1 .. n {
			total -= a[i][j] * solution[j]
		}
		solution[i] = total / a[i][i]
	}
	return solution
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
	if eval.status != .converged {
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
			perturbed := evaluate_system(f, shifted, mut eval)
			if eval.status != .converged {
				return newton_result(x, residual, iteration - 1, eval, eval.status)
			}
			for row in 0 .. n {
				jacobian[row][column] = (perturbed[row] - residual[row]) / perturbation
			}
		}
		mut negative_residual := []f64{len: n}
		for i in 0 .. n {
			negative_residual[i] = -residual[i]
		}
		step := solve_linear_system(jacobian, negative_residual) or {
			return newton_result(x, residual, iteration - 1, eval, .singular_jacobian)
		}
		for value in step {
			if !finite_value(value) {
				return newton_result(x, residual, iteration - 1, eval, .precision_limit)
			}
		}

		mut accepted := false
		mut factor := 1.0
		for _ in 0 .. 40 {
			mut candidate := []f64{len: n}
			for i in 0 .. n {
				candidate[i] = x[i] + factor * step[i]
			}
			candidate_residual := evaluate_system(f, candidate, mut eval)
			if eval.status != .converged {
				return newton_result(x, residual, iteration - 1, eval, eval.status)
			}
			candidate_norm := system_norm(candidate_residual)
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
		if norm <= params.abs_tol + params.rel_tol * initial_norm {
			return newton_result(x, residual, iteration, eval, .converged)
		}
		if step_norm <= params.step_tol {
			return newton_result(x, residual, iteration, eval, .precision_limit)
		}
	}
	return newton_result(x, residual, params.max_iter, eval, .max_iterations)
}
