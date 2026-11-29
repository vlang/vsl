module la

import math

// nnz returns the number of stored nonzeros in column-compressed storage.
pub fn (a &CCMatrix[T]) nnz() int {
	return a.nnz
}

// size returns the matrix dimensions as (rows, columns).
pub fn (a &CCMatrix[T]) size() (int, int) {
	return a.m, a.n
}

fn validate_cc_storage(a &CCMatrix[f64]) ! {
	if a.m < 0 || a.n < 0 || a.nnz < 0 || a.p.len != a.n + 1 || a.i.len != a.nnz
		|| a.x.len != a.nnz {
		return error('CSC matrix received malformed storage')
	}
	if a.p[0] != 0 || a.p[a.n] != a.nnz {
		return error('CSC matrix received malformed column pointers')
	}
	for column in 0 .. a.n {
		if a.p[column] < 0 || a.p[column] > a.p[column + 1] || a.p[column + 1] > a.nnz {
			return error('CSC matrix received malformed column pointers')
		}
		for position in a.p[column] .. a.p[column + 1] {
			row := a.i[position]
			if row < 0 || row >= a.m {
				return error('CSC matrix received an out-of-range row index')
			}
			if math.is_nan(a.x[position]) || math.is_inf(a.x[position], 0) {
				return error('CSC matrix requires finite values')
			}
		}
	}
}

fn validate_cc_vector(vector []f64, expected int) ! {
	if vector.len != expected {
		return error('CSC vector has the wrong length')
	}
	for value in vector {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('CSC vector must contain only finite values')
		}
	}
}

// matvec computes y = A * vector directly from column-compressed storage.
pub fn (a &CCMatrix[f64]) matvec(vector []f64) ![]f64 {
	validate_cc_storage(a) or {
		return err
	}
	validate_cc_vector(vector, a.n) or {
		return err
	}
	mut result := []f64{len: a.m}
	for column in 0 .. a.n {
		scale := vector[column]
		if scale == 0.0 {
			continue
		}
		for position in a.p[column] .. a.p[column + 1] {
			result[a.i[position]] += a.x[position] * scale
		}
	}
	for value in result {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('CSC matvec produced a non-finite value')
		}
	}
	return result
}

// rmatvec computes y = A^T * vector by walking the stored columns.
pub fn (a &CCMatrix[f64]) rmatvec(vector []f64) ![]f64 {
	validate_cc_storage(a) or {
		return err
	}
	validate_cc_vector(vector, a.m) or {
		return err
	}
	mut result := []f64{len: a.n}
	for column in 0 .. a.n {
		mut total := 0.0
		for position in a.p[column] .. a.p[column + 1] {
			total += a.x[position] * vector[a.i[position]]
		}
		if math.is_nan(total) || math.is_inf(total, 0) {
			return error('CSC rmatvec produced a non-finite value')
		}
		result[column] = total
	}
	return result
}
