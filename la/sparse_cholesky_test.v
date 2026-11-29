module la

import math

fn spd_tridiagonal() !&CSRMatrix[f64] {
	mut entries := Triplet.new[f64](3, 3, 7)
	entries.put(0, 0, 2.0)!
	entries.put(0, 1, -1.0)!
	entries.put(1, 0, -1.0)!
	entries.put(1, 1, 2.0)!
	entries.put(1, 2, -1.0)!
	entries.put(2, 1, -1.0)!
	entries.put(2, 2, 2.0)!
	return entries.to_csr()!
}

fn assert_sparse_residual(matrix &CSRMatrix[f64], x []f64, b []f64) {
	product := matrix.matvec(x) or {
		assert false, 'matvec failed'
		return
	}
	for i in 0 .. b.len {
		assert math.abs(product[i] - b[i]) < 1e-12
	}
}

fn test_sparse_cholesky_solves_spd_system() {
	matrix := spd_tridiagonal()!
	factor := matrix.factorize_cholesky() or {
		assert false, 'factorization failed: ${err}'
		return
	}
	assert factor.size == 3
	b := [f64(1.0), 2.0, 3.0]
	x := factor.solve(b) or {
		assert false, 'solve failed: ${err}'
		return
	}
	assert math.abs(x[0] - 2.5) < 1e-12
	assert math.abs(x[1] - 4.0) < 1e-12
	assert math.abs(x[2] - 3.5) < 1e-12
	assert_sparse_residual(matrix, x, b)
}

fn test_sparse_cholesky_reuses_factor_for_multiple_rhs() {
	matrix := spd_tridiagonal()!
	factor := matrix.factorize_cholesky()!
	solutions := factor.solve_many([[f64(1.0), 0.0, 0.0], [f64(0.0), 1.0, 0.0]])!
	assert solutions.len == 2
	assert math.abs(solutions[0][0] - 0.75) < 1e-12
	assert math.abs(solutions[0][1] - 0.5) < 1e-12
	assert math.abs(solutions[0][2] - 0.25) < 1e-12
	assert_sparse_residual(matrix, solutions[0], [f64(1.0), 0.0, 0.0])
	assert_sparse_residual(matrix, solutions[1], [f64(0.0), 1.0, 0.0])
}

fn test_sparse_cholesky_rejects_non_positive_definite_matrix() {
	mut entries := Triplet.new[f64](2, 2, 4)
	entries.put(0, 0, 1.0)!
	entries.put(0, 1, 2.0)!
	entries.put(1, 0, 2.0)!
	entries.put(1, 1, 1.0)!
	matrix := entries.to_csr()!
	matrix.factorize_cholesky() or {
		return
	}
	assert false, 'expected an indefinite matrix to be rejected'
}

fn test_sparse_cholesky_rejects_non_symmetric_matrix() {
	mut entries := Triplet.new[f64](2, 2, 3)
	entries.put(0, 0, 2.0)!
	entries.put(0, 1, 1.0)!
	entries.put(1, 1, 2.0)!
	matrix := entries.to_csr()!
	matrix.factorize_cholesky() or {
		return
	}
	assert false, 'expected a non-symmetric matrix to be rejected'
}

fn test_sparse_cholesky_validates_right_hand_side() {
	matrix := spd_tridiagonal()!
	factor := matrix.factorize_cholesky()!
	factor.solve([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected a wrong-length right-hand side to be rejected'
	factor.solve([f64(1.0), math.nan(), 3.0]) or {
		return
	}
	assert false, 'expected a non-finite right-hand side to be rejected'
}
