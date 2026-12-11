module la

import math

// CGResult contains the approximate solution and convergence diagnostics.
pub struct CGResult {
pub:
	x             []f64
	iterations    int
	residual_norm f64
	converged     bool
}

// GMRESResult contains the approximate solution and convergence diagnostics.
pub struct GMRESResult {
pub:
	x             []f64
	iterations    int
	residual_norm f64
	converged     bool
}

// conjugate_gradient solves A*x=b for a symmetric positive-definite CSR matrix.
// It returns a non-converged result when the iteration limit is reached and an
// error when the iteration encounters non-positive curvature or invalid input.
pub fn (a &CSRMatrix[f64]) conjugate_gradient(b []f64, tolerance f64, max_iterations int) !CGResult {
	return conjugate_gradient_impl(a, b, tolerance, max_iterations, [])
}

// preconditioned_conjugate_gradient solves A*x=b using the Jacobi
// preconditioner formed from the positive diagonal of A.
pub fn (a &CSRMatrix[f64]) preconditioned_conjugate_gradient(b []f64, tolerance f64, max_iterations int) !CGResult {
	diagonal := jacobi_preconditioner(a)!
	return conjugate_gradient_impl(a, b, tolerance, max_iterations, diagonal)
}

fn conjugate_gradient_impl(a &CSRMatrix[f64], b []f64, tolerance f64, max_iterations int, diagonal []f64) !CGResult {
	if a.m != a.n {
		return error('conjugate_gradient requires a square matrix, got ${a.m}x${a.n}')
	}
	if b.len != a.n {
		return error('conjugate_gradient right-hand side length ${b.len} does not match matrix size ${a.n}')
	}
	if !math.is_finite(tolerance) || tolerance <= 0.0 {
		return error('conjugate_gradient tolerance must be finite and positive')
	}
	if max_iterations <= 0 {
		return error('conjugate_gradient maximum iterations must be positive')
	}
	for value in b {
		if !math.is_finite(value) {
			return error('conjugate_gradient right-hand side must contain only finite values')
		}
	}
	for value in a.x {
		if !math.is_finite(value) {
			return error('conjugate_gradient matrix values must be finite')
		}
	}

	mut x := []f64{len: a.n}
	mut r := b.clone()
	mut z := []f64{len: a.n}
	apply_cg_preconditioner_into(r, diagonal, mut z)
	mut p := z.clone()
	mut ap := []f64{len: a.n}
	mut actual_residual := []f64{len: a.n}
	residual_squared := sparse_dot_fast(r, r)
	if !math.is_finite(residual_squared) {
		return error('conjugate_gradient residual norm overflowed')
	}
	norm_b := math.sqrt(residual_squared)
	target := tolerance * norm_b
	if !math.is_finite(target) {
		return error('conjugate_gradient residual tolerance overflowed')
	}
	mut residual_norm := norm_b
	if residual_norm <= target {
		return CGResult{
			x:             x
			iterations:    0
			residual_norm: residual_norm
			converged:     true
		}
	}
	mut rho := sparse_dot_fast(r, z)
	if !math.is_finite(rho) || rho <= 0.0 {
		return error('conjugate_gradient preconditioned residual product is non-positive or non-finite')
	}

	for iteration in 0 .. max_iterations {
		a.matvec_into(p, mut ap)!
		curvature := sparse_dot_fast(p, ap)
		if !math.is_finite(curvature) {
			return error('conjugate_gradient encountered non-finite curvature')
		}
		if curvature <= 0.0 {
			return error('conjugate_gradient encountered non-positive curvature; matrix may not be positive definite')
		}
		alpha := rho / curvature
		if !math.is_finite(alpha) {
			return error('conjugate_gradient step size is non-finite')
		}
		cg_update_xr(a.n, alpha, p, ap, mut x, mut r)
		next_residual_squared := sparse_dot_fast(r, r)
		if !math.is_finite(next_residual_squared) || next_residual_squared < 0.0 {
			return error('conjugate_gradient residual norm became non-finite')
		}
		residual_norm = math.sqrt(next_residual_squared)
		if residual_norm <= target {
			a.matvec_into(x, mut ap)!
			cg_compute_residual(a.n, b, ap, mut actual_residual)
			actual_residual_squared := sparse_dot_fast(actual_residual, actual_residual)
			if !math.is_finite(actual_residual_squared) || actual_residual_squared < 0.0 {
				return error('conjugate_gradient true residual norm became non-finite')
			}
			residual_norm = math.sqrt(actual_residual_squared)
			if residual_norm <= target {
				return CGResult{
					x:             x
					iterations:    iteration + 1
					residual_norm: residual_norm
					converged:     true
				}
			}
			for i in 0 .. a.n {
				r[i] = actual_residual[i]
			}
			apply_cg_preconditioner_into(r, diagonal, mut z)
			rho = sparse_dot_fast(r, z)
			if !math.is_finite(rho) || rho <= 0.0 {
				return error('conjugate_gradient preconditioned residual product is non-positive or non-finite')
			}
			for i in 0 .. a.n {
				p[i] = z[i]
			}
			continue
		}
		apply_cg_preconditioner_into(r, diagonal, mut z)
		next_rho := sparse_dot_fast(r, z)
		if !math.is_finite(next_rho) || next_rho <= 0.0 {
			return error('conjugate_gradient preconditioned residual product is non-positive or non-finite')
		}
		beta := next_rho / rho
		cg_update_direction(a.n, beta, z, mut p)
		rho = next_rho
	}

	a.matvec_into(x, mut ap)!
	cg_compute_residual(a.n, b, ap, mut actual_residual)
	actual_residual_squared := sparse_dot_fast(actual_residual, actual_residual)
	if !math.is_finite(actual_residual_squared) || actual_residual_squared < 0.0 {
		return error('conjugate_gradient true residual norm became non-finite')
	}
	actual_residual_norm := math.sqrt(actual_residual_squared)
	return CGResult{
		x:             x
		iterations:    max_iterations
		residual_norm: actual_residual_norm
		converged:     actual_residual_norm <= target
	}
}

@[direct_array_access]
fn sparse_dot_fast(u []f64, v []f64) f64 {
	mut sum := 0.0
	for i in 0 .. u.len {
		sum += u[i] * v[i]
	}
	return sum
}

@[direct_array_access]
fn cg_update_xr(n int, alpha f64, p []f64, ap []f64, mut x []f64, mut r []f64) {
	for i in 0 .. n {
		x[i] += alpha * p[i]
		r[i] -= alpha * ap[i]
	}
}

@[direct_array_access]
fn cg_update_direction(n int, beta f64, z []f64, mut p []f64) {
	for i in 0 .. n {
		p[i] = z[i] + beta * p[i]
	}
}

@[direct_array_access]
fn cg_compute_residual(n int, b []f64, ax []f64, mut out []f64) {
	for i in 0 .. n {
		out[i] = b[i] - ax[i]
	}
}

fn jacobi_preconditioner(a &CSRMatrix[f64]) ![]f64 {
	if a.m != a.n {
		return error('preconditioned_conjugate_gradient requires a square matrix')
	}
	mut diagonal := []f64{len: a.n}
	for row in 0 .. a.n {
		mut found := false
		for k in a.p[row] .. a.p[row + 1] {
			if a.j[k] == row {
				diagonal[row] = a.x[k]
				found = true
				break
			}
		}
		if !found || !math.is_finite(diagonal[row]) || diagonal[row] <= 0.0 {
			return error('preconditioned_conjugate_gradient requires a finite positive diagonal')
		}
	}
	return diagonal
}

@[direct_array_access]
fn apply_cg_preconditioner_into(residual []f64, diagonal []f64, mut out []f64) {
	if diagonal.len == 0 {
		for i in 0 .. residual.len {
			out[i] = residual[i]
		}
		return
	}
	for i in 0 .. residual.len {
		out[i] = residual[i] / diagonal[i]
	}
}

// gmres solves a square CSR system with restarted, unpreconditioned GMRES.
// The initial guess is zero; a non-converged result reports the true residual.
pub fn (a &CSRMatrix[f64]) gmres(b []f64, tolerance f64, max_iterations int, restart int) !GMRESResult {
	return gmres_impl(a, b, tolerance, max_iterations, restart, [])
}

// preconditioned_gmres solves a square CSR system using right Jacobi
// preconditioning. Its diagonal entries must be finite and nonzero.
pub fn (a &CSRMatrix[f64]) preconditioned_gmres(b []f64, tolerance f64, max_iterations int, restart int) !GMRESResult {
	diagonal := right_jacobi_preconditioner(a, 'preconditioned_gmres')!
	return gmres_impl(a, b, tolerance, max_iterations, restart, diagonal)
}

fn gmres_impl(a &CSRMatrix[f64], b []f64, tolerance f64, max_iterations int, restart int, diagonal []f64) !GMRESResult {
	if a.m != a.n {
		return error('gmres requires a square matrix, got ${a.m}x${a.n}')
	}
	if b.len != a.n {
		return error('gmres right-hand side length ${b.len} does not match matrix size ${a.n}')
	}
	if !math.is_finite(tolerance) || tolerance <= 0.0 {
		return error('gmres tolerance must be finite and positive')
	}
	if max_iterations <= 0 {
		return error('gmres maximum iterations must be positive')
	}
	if restart <= 0 {
		return error('gmres restart length must be positive')
	}
	for value in b {
		if !math.is_finite(value) {
			return error('gmres right-hand side must contain only finite values')
		}
	}
	for value in a.x {
		if !math.is_finite(value) {
			return error('gmres matrix values must be finite')
		}
	}

	mut x := []f64{len: a.n}
	mut residual := b.clone()
	mut residual_norm := stable_vector_norm(residual)!
	target := tolerance * residual_norm
	if !math.is_finite(target) {
		return error('gmres residual tolerance overflowed')
	}
	if residual_norm <= target {
		return GMRESResult{
			x:             x
			iterations:    0
			residual_norm: residual_norm
			converged:     true
		}
	}

	max_cycle := math.min(restart, math.min(max_iterations, a.n))
	mut basis := [][]f64{len: max_cycle + 1, init: []f64{len: a.n}}
	mut hessenberg := [][]f64{len: max_cycle + 1, init: []f64{len: max_cycle}}
	mut precond_dirs := if diagonal.len == 0 {
		[][]f64{}
	} else {
		[][]f64{len: max_cycle, init: []f64{len: a.n}}
	}
	mut cosines := []f64{len: max_cycle}
	mut sines := []f64{len: max_cycle}
	mut g := []f64{len: max_cycle + 1}
	mut work := []f64{len: a.n}
	mut coefficients := []f64{len: max_cycle}

	mut iterations := 0
	for iterations < max_iterations {
		mut cycle_length := restart
		remaining_iterations := max_iterations - iterations
		if cycle_length > remaining_iterations {
			cycle_length = remaining_iterations
		}
		if cycle_length > a.n {
			cycle_length = a.n
		}
		gmres_normalize_into(a.n, residual, residual_norm, mut basis[0])
		g[0] = residual_norm
		mut active_columns := 0
		mut breakdown := false

		for column in 0 .. cycle_length {
			for row in 0 .. column + 2 {
				hessenberg[row][column] = 0.0
			}
			if diagonal.len == 0 {
				a.matvec_into(basis[column], mut work)!
			} else {
				apply_right_jacobi_preconditioner_into(basis[column], diagonal, mut
					precond_dirs[column], 'preconditioned_gmres')!
				a.matvec_into(precond_dirs[column], mut work)!
			}
			for _ in 0 .. 2 {
				for row in 0 .. column + 1 {
					correction := sparse_dot_fast(basis[row], work)
					if !math.is_finite(correction) {
						return error('gmres Arnoldi orthogonalization became non-finite')
					}
					hessenberg[row][column] += correction
					gmres_sub_scaled(a.n, correction, basis[row], mut work)
				}
			}
			arnoldi_norm := stable_vector_norm(work)!
			hessenberg[column + 1][column] = arnoldi_norm
			if arnoldi_norm > 0.0 {
				gmres_normalize_into(a.n, work, arnoldi_norm, mut basis[column + 1])
			}

			for row in 0 .. column {
				top := cosines[row] * hessenberg[row][column] +
					sines[row] * hessenberg[row + 1][column]
				bottom := -sines[row] * hessenberg[row][column] +
					cosines[row] * hessenberg[row + 1][column]
				hessenberg[row][column] = top
				hessenberg[row + 1][column] = bottom
			}
			rotation_norm := stable_hypot(hessenberg[column][column],
				hessenberg[column + 1][column])
			if !math.is_finite(rotation_norm) {
				return error('gmres Givens rotation became non-finite')
			}
			if rotation_norm == 0.0 {
				breakdown = true
				break
			}
			cosines[column] = hessenberg[column][column] / rotation_norm
			sines[column] = hessenberg[column + 1][column] / rotation_norm
			hessenberg[column][column] = rotation_norm
			hessenberg[column + 1][column] = 0.0
			g[column + 1] = -sines[column] * g[column]
			g[column] *= cosines[column]
			iterations++
			active_columns = column + 1

			if arnoldi_norm == 0.0 {
				breakdown = true
			}
			if math.abs(g[column + 1]) <= target || breakdown {
				break
			}
		}
		if active_columns == 0 {
			return GMRESResult{
				x:             x
				iterations:    iterations
				residual_norm: residual_norm
				converged:     false
			}
		}

		gmres_back_substitute_into(hessenberg, g, active_columns, mut coefficients)!
		for column in 0 .. active_columns {
			dir := if diagonal.len == 0 { basis[column] } else { precond_dirs[column] }
			gmres_add_scaled(a.n, coefficients[column], dir, mut x)
		}
		a.matvec_into(x, mut work)!
		cg_compute_residual(a.n, b, work, mut residual)
		residual_norm = stable_vector_norm(residual)!
		if residual_norm <= target {
			return GMRESResult{
				x:             x
				iterations:    iterations
				residual_norm: residual_norm
				converged:     true
			}
		}
		if breakdown {
			return GMRESResult{
				x:             x
				iterations:    iterations
				residual_norm: residual_norm
				converged:     false
			}
		}
	}
	return GMRESResult{
		x:             x
		iterations:    iterations
		residual_norm: residual_norm
		converged:     false
	}
}

@[direct_array_access]
fn gmres_normalize_into(n int, src []f64, scale f64, mut dst []f64) {
	for i in 0 .. n {
		dst[i] = src[i] / scale
	}
}

@[direct_array_access]
fn gmres_sub_scaled(n int, factor f64, vec []f64, mut target []f64) {
	for i in 0 .. n {
		target[i] -= factor * vec[i]
	}
}

@[direct_array_access]
fn gmres_add_scaled(n int, factor f64, vec []f64, mut target []f64) {
	for i in 0 .. n {
		target[i] += factor * vec[i]
	}
}

fn right_jacobi_preconditioner(a &CSRMatrix[f64], method string) ![]f64 {
	if a.m != a.n {
		return error('${method} requires a square matrix')
	}
	mut diagonal := []f64{len: a.n}
	for row in 0 .. a.n {
		mut found := false
		for k in a.p[row] .. a.p[row + 1] {
			if a.j[k] == row {
				diagonal[row] = a.x[k]
				found = true
				break
			}
		}
		if !found || !math.is_finite(diagonal[row]) || diagonal[row] == 0.0 {
			return error('${method} requires a finite nonzero diagonal')
		}
	}
	return diagonal
}

fn apply_right_jacobi_preconditioner(vector []f64, diagonal []f64, method string) ![]f64 {
	mut result := []f64{len: vector.len}
	apply_right_jacobi_preconditioner_into(vector, diagonal, mut result, method)!
	return result
}

@[direct_array_access]
fn apply_right_jacobi_preconditioner_into(vector []f64, diagonal []f64, mut out []f64, method string) ! {
	for index in 0 .. vector.len {
		out[index] = vector[index] / diagonal[index]
		if !math.is_finite(out[index]) {
			return error('${method} Jacobi preconditioner produced a non-finite value')
		}
	}
}

fn gmres_back_substitute_into(hessenberg [][]f64, g []f64, size int, mut solution []f64) ! {
	for row := size - 1; row >= 0; row-- {
		mut value := g[row]
		for column in row + 1 .. size {
			value -= hessenberg[row][column] * solution[column]
		}
		diagonal := hessenberg[row][row]
		if !math.is_finite(diagonal) || diagonal == 0.0 {
			return error('gmres encountered a singular Hessenberg system')
		}
		solution[row] = value / diagonal
		if !math.is_finite(solution[row]) {
			return error('gmres Hessenberg solution became non-finite')
		}
	}
}

fn stable_vector_norm(vector []f64) !f64 {
	mut length := 0.0
	for value in vector {
		if !math.is_finite(value) {
			return error('gmres vector contains a non-finite value')
		}
		length = stable_hypot(length, value)
		if !math.is_finite(length) {
			return error('gmres vector norm became non-finite')
		}
	}
	return length
}

fn stable_hypot(left f64, right f64) f64 {
	abs_left := math.abs(left)
	abs_right := math.abs(right)
	if abs_left > abs_right {
		ratio := abs_right / abs_left
		return abs_left * math.sqrt(1.0 + ratio * ratio)
	}
	if abs_right > 0.0 {
		ratio := abs_left / abs_right
		return abs_right * math.sqrt(1.0 + ratio * ratio)
	}
	return 0.0
}
