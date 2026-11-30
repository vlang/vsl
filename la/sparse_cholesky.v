module la

import math

// SparseCholesky is a reusable lower-triangular Cholesky factor of a sparse
// symmetric positive-definite f64 CSR matrix. It stores only nonzero entries
// and supports repeated solves against different right-hand sides. `rows`
// holds the nonzeros of L by row; `columns` holds the same nonzeros indexed by
// column so backward substitution can visit only nonzeros.
pub struct SparseCholesky {
pub:
	size int
mut:
	rows    []map[int]f64
	columns []map[int]f64
}

fn sparse_cholesky_values(a &CSRMatrix[f64]) ![]map[int]f64 {
	if a.m != a.n {
		return error('sparse Cholesky requires a square matrix, got ${a.m}x${a.n}')
	}
	if a.m < 0 || a.nnz < 0 || a.p.len != a.m + 1 || a.j.len != a.nnz || a.x.len != a.nnz {
		return error('sparse Cholesky received malformed CSR storage')
	}
	if a.p[0] != 0 || a.p[a.m] != a.nnz {
		return error('sparse Cholesky received malformed row pointers')
	}
	mut rows := []map[int]f64{len: a.m}
	for row in 0 .. a.m {
		rows[row] = map[int]f64{}
		if a.p[row] < 0 || a.p[row] > a.p[row + 1] || a.p[row + 1] > a.nnz {
			return error('sparse Cholesky received malformed row pointers')
		}
		for position in a.p[row] .. a.p[row + 1] {
			column := a.j[position]
			value := a.x[position]
			if column < 0 || column >= a.n {
				return error('sparse Cholesky received an out-of-range column index')
			}
			if !math.is_finite(value) {
				return error('sparse Cholesky requires finite matrix values')
			}
			rows[row][column] += value
			if !math.is_finite(rows[row][column]) {
				return error('sparse Cholesky duplicate entries produced a non-finite value')
			}
		}
	}
	// Symmetry is part of the contract: do not silently factor a lower triangle
	// of a non-symmetric matrix.
	for row in 0 .. a.m {
		for column, value in rows[row] {
			transpose := rows[column][row] or { 0.0 }
			scale := math.max(1.0, math.max(math.abs(value), math.abs(transpose)))
			if math.abs(value - transpose) > 1e-12 * scale {
				return error('sparse Cholesky requires a symmetric matrix')
			}
		}
	}
	return rows
}

fn sparse_intersection_product(left map[int]f64, right map[int]f64, limit int) f64 {
	mut total := 0.0
	if left.len <= right.len {
		for k, value in left {
			if k >= limit {
				continue
			}
			coefficient := right[k] or { 0.0 }
			if coefficient != 0.0 {
				total += value * coefficient
			}
		}
	} else {
		for k, coefficient in right {
			if k >= limit {
				continue
			}
			value := left[k] or { 0.0 }
			if value != 0.0 {
				total += value * coefficient
			}
		}
	}
	return total
}

// factorize_cholesky computes L such that A = L * L^T for a symmetric
// positive-definite CSR matrix. Non-positive pivots and non-finite eliminations
// are reported as errors.
pub fn (a &CSRMatrix[f64]) factorize_cholesky() !&SparseCholesky {
	values := sparse_cholesky_values(a) or {
		return err
	}
	n := a.m
	mut lower := []map[int]f64{len: n}
	mut columns := []map[int]f64{len: n}
	for i in 0 .. n {
		lower[i] = map[int]f64{}
		columns[i] = map[int]f64{}
	}
	for i in 0 .. n {
		// Visit candidate columns in increasing order. Only a stored L[i][j]
		// can extend the fill path to the nonzeros of row j, so candidates are
		// added lazily and no (i, j) pair without a possible fill is examined.
		mut candidates := map[int]bool{}
		for column in values[i].keys() {
			if column <= i {
				candidates[column] = true
			}
		}
		candidates[i] = true
		mut pending := candidates.keys()
		pending.sort()
		mut next := 0
		for next < pending.len {
			j := pending[next]
			next++
			mut total := values[i][j] or { 0.0 }
			if j > 0 && lower[i].len > 0 && lower[j].len > 0 {
				total -= sparse_intersection_product(lower[i], lower[j], j)
			}
			if i == j {
				if total <= 0.0 || !math.is_finite(total) {
					return error('sparse Cholesky found a non-positive or non-finite pivot at ${i}')
				}
				lower[i][i] = math.sqrt(total)
				continue
			}
			diagonal := lower[j][j] or {
				return error('sparse Cholesky is missing a diagonal factor')
			}
			entry := total / diagonal
			if !math.is_finite(entry) {
				return error('sparse Cholesky produced a non-finite factor')
			}
			if entry == 0.0 {
				continue
			}
			lower[i][j] = entry
			columns[j][i] = entry
			for filled in lower[j].keys() {
				if filled < j && !candidates[filled] {
					candidates[filled] = true
					pending << filled
				}
			}
			if pending.len > next {
				mut tail := pending[next..].clone()
				tail.sort()
				for offset, column in tail {
					pending[next + offset] = column
				}
			}
		}
	}
	return &SparseCholesky{ size: n, rows: lower, columns: columns }
}

fn sparse_cholesky_check(factor &SparseCholesky, b []f64) ! {
	if factor.size < 0 || factor.rows.len != factor.size || factor.columns.len != factor.size {
		return error('sparse Cholesky factor is malformed')
	}
	if b.len != factor.size {
		return error('sparse Cholesky right-hand side has the wrong length')
	}
	for value in b {
		if !math.is_finite(value) {
			return error('sparse Cholesky right-hand side must be finite')
		}
	}
}

// solve performs forward and backward substitution for one right-hand side.
// Both substitutions visit only the stored nonzeros of the factor.
pub fn (factor &SparseCholesky) solve(b []f64) ![]f64 {
	sparse_cholesky_check(factor, b) or {
		return err
	}
	n := factor.size
	mut intermediate := []f64{len: n}
	for i in 0 .. n {
		mut total := b[i]
		for j, value in factor.rows[i] {
			if j >= i {
				continue
			}
			total -= value * intermediate[j]
		}
		diagonal := factor.rows[i][i] or {
			return error('sparse Cholesky factor is missing a diagonal entry')
		}
		intermediate[i] = total / diagonal
		if !math.is_finite(intermediate[i]) {
			return error('sparse Cholesky forward substitution produced a non-finite value')
		}
	}
	mut solution := []f64{len: n}
	for i := n - 1; i >= 0; i-- {
		mut total := intermediate[i]
		for row, value in factor.columns[i] {
			total -= value * solution[row]
		}
		if !math.is_finite(total) {
			return error('sparse Cholesky backward substitution produced a non-finite value')
		}
		diagonal := factor.rows[i][i] or {
			return error('sparse Cholesky factor is missing a diagonal entry')
		}
		solution[i] = total / diagonal
		if !math.is_finite(solution[i]) {
			return error('sparse Cholesky backward substitution produced a non-finite value')
		}
	}
	return solution
}

// solve_many reuses the factorization for several right-hand sides.
pub fn (factor &SparseCholesky) solve_many(rhs [][]f64) ![][]f64 {
	mut solutions := [][]f64{len: rhs.len}
	for i, vector in rhs {
		solutions[i] = factor.solve(vector) or {
			return err
		}
	}
	return solutions
}
