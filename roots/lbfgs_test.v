module roots

import math
import vsl.func

fn lbfgs_test_quadratic(x []f64, params []f64) f64 {
	mut sum := 0.0
	for i, xi in x {
		target := params[i]
		weight := params[i + x.len]
		d := xi - target
		sum += weight * d * d
	}
	return sum
}

fn lbfgs_test_quadratic_grad(x []f64, params []f64) []f64 {
	mut g := []f64{len: x.len}
	for i, xi in x {
		g[i] = 2.0 * params[i + x.len] * (xi - params[i])
	}
	return g
}

fn lbfgs_test_rosenbrock_nd(x []f64, _ []f64) f64 {
	mut sum := 0.0
	for i := 0; i + 1 < x.len; i++ {
		a := 1.0 - x[i]
		b := x[i + 1] - x[i] * x[i]
		sum += a * a + 100.0 * b * b
	}
	return sum
}

fn lbfgs_test_rosenbrock_nd_grad(x []f64, _ []f64) []f64 {
	n := x.len
	mut g := []f64{len: n}
	for i := 0; i + 1 < n; i++ {
		t1 := x[i + 1] - x[i] * x[i]
		g[i] += -2.0 * (1.0 - x[i]) - 400.0 * x[i] * t1
		g[i + 1] += 200.0 * t1
	}
	return g
}

// L2-regularized binary logistic regression loss:
// L(w) = (1/m) * sum_j log(1 + exp(-y_j * (X_j . w))) + 0.5 * reg * ||w||^2
fn lbfgs_test_logreg_loss(w []f64, params []f64) f64 {
	n_samples := int(params[0])
	n_features := w.len
	reg := params[1]
	mut loss := 0.0
	mut offset := 2
	for _ in 0 .. n_samples {
		label := params[offset]
		offset++
		mut z := 0.0
		for j in 0 .. n_features {
			z += params[offset + j] * w[j]
		}
		offset += n_features
		yz := label * z
		if yz >= 0.0 {
			loss += math.log(1.0 + math.exp(-yz))
		} else {
			loss += -yz + math.log(1.0 + math.exp(yz))
		}
	}
	mut reg_term := 0.0
	for wj in w {
		reg_term += wj * wj
	}
	return loss / f64(n_samples) + 0.5 * reg * reg_term
}

fn lbfgs_test_logreg_grad(w []f64, params []f64) []f64 {
	n_samples := int(params[0])
	n_features := w.len
	reg := params[1]
	mut grad := []f64{len: n_features}
	mut offset := 2
	for _ in 0 .. n_samples {
		label := params[offset]
		offset++
		mut z := 0.0
		for j in 0 .. n_features {
			z += params[offset + j] * w[j]
		}
		yz := label * z
		sig := if yz >= 0.0 {
			e := math.exp(-yz)
			e / (1.0 + e)
		} else {
			1.0 / (1.0 + math.exp(yz))
		}
		coeff := -label * sig / f64(n_samples)
		for j in 0 .. n_features {
			grad[j] += coeff * params[offset + j]
		}
		offset += n_features
	}
	for j in 0 .. n_features {
		grad[j] += reg * w[j]
	}
	return grad
}

fn test_lbfgs_minimizes_quadratic_bowl_2d_and_100d() {
	params_2d := [2.0, -3.0, 1.0, 10.0]
	obj_2d := func.FnND.new_with_params(lbfgs_test_quadratic, params_2d)
	mut opt_2d := LBFGS.new_with_params(obj_2d, lbfgs_test_quadratic_grad, LBFGSParams{
		x0:           [0.0, 0.0]
		gradient_tol: 1e-8
		step_tol:     0.0
	})
	res_2d := opt_2d.solve()!
	assert res_2d.status == .converged
	assert math.abs(res_2d.x[0] - 2.0) < 1e-7
	assert math.abs(res_2d.x[1] + 3.0) < 1e-7
	assert res_2d.fx < 1e-14

	// 100D anisotropic quadratic bowl.
	dim := 100
	mut params_100d := []f64{len: 2 * dim}
	for i in 0 .. dim {
		params_100d[i] = f64((i % 11) - 5) * 0.5
		params_100d[dim + i] = 1.0 + f64(i % 10)
	}
	obj_100d := func.FnND.new_with_params(lbfgs_test_quadratic, params_100d)
	mut opt_100d := LBFGS.new_with_params(obj_100d, lbfgs_test_quadratic_grad, LBFGSParams{
		x0:           []f64{len: dim}
		m:            10
		gradient_tol: 1e-7
		step_tol:     0.0
	})
	res_100d := opt_100d.solve()!
	assert res_100d.status == .converged
	assert res_100d.fx < 1e-12
	for i in 0 .. dim {
		assert math.abs(res_100d.x[i] - params_100d[i]) < 1e-6
	}
}

fn test_lbfgs_minimizes_2d_and_100d_rosenbrock() {
	obj := func.FnND.new(lbfgs_test_rosenbrock_nd)
	mut opt_2d := LBFGS.new_with_params(obj, lbfgs_test_rosenbrock_nd_grad, LBFGSParams{
		x0:           [-1.2, 1.0]
		gradient_tol: 1e-6
		step_tol:     0.0
		n_max:        500
	})
	res_2d := opt_2d.solve()!
	assert res_2d.status == .converged
	assert math.abs(res_2d.x[0] - 1.0) < 1e-5
	assert math.abs(res_2d.x[1] - 1.0) < 1e-5
	assert res_2d.fx < 1e-10

	dim := 100
	mut x0 := []f64{len: dim}
	for i in 0 .. dim {
		x0[i] = if i % 2 == 0 { -1.2 } else { 1.0 }
	}
	mut opt_100d := LBFGS.new_with_params(obj, lbfgs_test_rosenbrock_nd_grad, LBFGSParams{
		x0:           x0
		m:            10
		gradient_tol: 1e-6
		step_tol:     0.0
		n_max:        2000
		max_evals:    20000
	})
	res_100d := opt_100d.solve()!
	assert res_100d.status == .converged
	assert res_100d.fx < 1e-9
	for xi in res_100d.x {
		assert math.abs(xi - 1.0) < 1e-4
	}
}

fn test_lbfgs_logistic_regression_and_armijo_mode() {
	n_samples := 40
	n_features := 8
	reg := 0.05
	mut params := []f64{cap: 2 + n_samples * (1 + n_features)}
	params << f64(n_samples)
	params << reg
	for i in 0 .. n_samples {
		label := if i % 2 == 0 { 1.0 } else { -1.0 }
		params << label
		for j in 0 .. n_features {
			base := math.sin(f64((i + 1) * (j + 2))) * 0.5
			signal := if j == 0 { 0.8 * label } else { 0.0 }
			params << base + signal
		}
	}
	obj := func.FnND.new_with_params(lbfgs_test_logreg_loss, params)
	mut opt_wolfe := LBFGS.new_with_params(obj, lbfgs_test_logreg_grad, LBFGSParams{
		x0:           []f64{len: n_features}
		m:            8
		gradient_tol: 1e-8
		step_tol:     0.0
	})
	res_wolfe := opt_wolfe.solve()!
	assert res_wolfe.status == .converged
	assert res_wolfe.gradient_norm <= 1e-8

	mut opt_armijo := LBFGS.new_with_params(obj, lbfgs_test_logreg_grad, LBFGSParams{
		x0:           []f64{len: n_features}
		m:            8
		gradient_tol: 1e-8
		step_tol:     0.0
		use_wolfe:    false
	})
	res_armijo := opt_armijo.solve()!
	assert res_armijo.status == .converged
	for j in 0 .. n_features {
		assert math.abs(res_wolfe.x[j] - res_armijo.x[j]) < 1e-6
	}
}

fn test_lbfgs_handles_guards_limits_and_invalid_inputs() {
	non_finite := func.FnND.new(bfgs_test_non_finite)
	mut opt_nf := LBFGS.new_with_params(non_finite, bfgs_test_constant_gradient, LBFGSParams{
		x0: [0.0]
	})
	res_nf := opt_nf.solve()!
	assert res_nf.status == .non_finite_function_value

	flat := func.FnND.new(bfgs_test_flat)
	mut opt_bad_grad := LBFGS.new_with_params(flat, bfgs_test_bad_gradient, LBFGSParams{
		x0: [0.0]
	})
	res_bad_grad := opt_bad_grad.solve()!
	assert res_bad_grad.status == .invalid_gradient

	bounded := func.FnND.new(bfgs_test_bounded_quadratic)
	mut opt_bounded := LBFGS.new_with_params(bounded, bfgs_test_bounded_quadratic_gradient,
		LBFGSParams{
			x0:       [0.0]
			step_tol: 0.0
		})
	res_bounded := opt_bounded.solve()!
	assert res_bounded.status == .converged
	assert math.abs(res_bounded.x[0] + 0.5) < 1e-6

	mut opt_bad_m := LBFGS.new_with_params(flat, bfgs_test_constant_gradient, LBFGSParams{
		x0: [0.0]
		m:  0
	})
	opt_bad_m.solve() or {
		assert err.code() == 4
		return
	}
	assert false, 'expected m=0 to return invalid parameter error'
}
