module la

import math

// SparseLU is a reusable, pure-V LU factorization of a square f64 CSR matrix.
// The internal rows store the unit-lower multipliers and upper factor in compact arrays.
pub struct SparseLU {
	size int
mut:
	order       []int
	l_cols      [][]int
	l_vals      [][]f64
	u_cols      [][]int
	u_vals      [][]f64
	u_diag      []f64
	permutation []int
}

// factorize_lu computes a partial-pivoted LU factorization without converting
// the matrix to dense storage. It returns an error for nonsquare or malformed
// CSR input, non-finite values, singular pivots, or non-finite elimination
// results. Singularity is determined by an exactly zero pivot; no condition
// estimate or near-singularity threshold is applied.
@[direct_array_access]
pub fn (a &CSRMatrix[f64]) factorize_lu() !&SparseLU {
	if a.m != a.n {
		return error('CSR LU factorization requires a square matrix, got ${a.m}x${a.n}')
	}
	if a.m < 0 || a.nnz < 0 || a.p.len != a.m + 1 || a.j.len != a.nnz || a.x.len != a.nnz {
		return error('CSR LU factorization received malformed CSR storage')
	}
	if a.p[0] != 0 || a.p[a.m] != a.nnz {
		return error('CSR LU factorization received malformed row pointers')
	}

	n := a.n
	mut order := []int{len: n}
	mut inv_order := []int{len: n}
	mut permutation := []int{len: n}
	mut row_eliminated := []bool{len: n}
	mut seen_elim := []int{len: n, init: -1}

	mut l_cols := [][]int{len: n}
	mut l_vals := [][]f64{len: n}
	mut u_cols := [][]int{len: n}
	mut u_vals := [][]f64{len: n}
	mut u_diag := []f64{len: n}
	mut col_rows := [][]int{len: n}

	mut work := []f64{len: n}
	mut work_mark := []int{len: n, init: -1}
	mut mark_stamp := 0

	// Coalesce duplicate column entries per row using dense workspace and populate active lists.
	for row in 0 .. n {
		order[row] = row
		inv_order[row] = row
		permutation[row] = row
		if a.p[row] < 0 || a.p[row] > a.p[row + 1] || a.p[row + 1] > a.nnz {
			return error('CSR LU factorization received malformed row pointers')
		}
		row_nnz := a.p[row + 1] - a.p[row]
		mut cols := []int{cap: row_nnz}
		mark_stamp++
		for position in a.p[row] .. a.p[row + 1] {
			column := a.j[position]
			value := a.x[position]
			if column < 0 || column >= n {
				return error('CSR LU factorization received an out-of-range column index')
			}
			if !math.is_finite(value) {
				return error('CSR LU factorization requires finite matrix values')
			}
			if work_mark[column] == mark_stamp {
				work[column] += value
				if !math.is_finite(work[column]) {
					return error('CSR LU factorization produced a non-finite assembled value')
				}
			} else {
				work_mark[column] = mark_stamp
				work[column] = value
				cols << column
			}
		}
		mut vals := []f64{cap: cols.len}
		mut write_idx := 0
		for column in cols {
			val := work[column]
			if val != 0.0 {
				cols[write_idx] = column
				vals << val
				col_rows[column] << row
				write_idx++
			}
		}
		cols.trim(write_idx)
		u_cols[row] = cols
		u_vals[row] = vals
	}

	mut piv_cols := []int{}
	mut piv_vals := []f64{}

	for pivot_column in 0 .. n {
		mut pivot_row_id := -1
		mut pivot_magnitude := 0.0
		mut pivot_val := 0.0
		candidates := col_rows[pivot_column]
		for row_id in candidates {
			if row_eliminated[row_id] {
				continue
			}
			cols := u_cols[row_id]
			vals := u_vals[row_id]
			for idx in 0 .. cols.len {
				if cols[idx] == pivot_column {
					val := vals[idx]
					magnitude := math.abs(val)
					if magnitude > 0.0
						&& (magnitude > pivot_magnitude
							|| (magnitude == pivot_magnitude && inv_order[row_id] < inv_order[pivot_row_id])) {
						pivot_magnitude = magnitude
						pivot_row_id = row_id
						pivot_val = val
					}
					break
				}
			}
		}
		if pivot_magnitude == 0.0 || pivot_row_id < 0 {
			return error('CSR LU factorization found a singular pivot at column ${pivot_column}')
		}

		pivot_row := inv_order[pivot_row_id]
		if pivot_row != pivot_column {
			orig_id := order[pivot_column]
			order[pivot_column] = pivot_row_id
			order[pivot_row] = orig_id
			inv_order[pivot_row_id] = pivot_column
			inv_order[orig_id] = pivot_row
			permutation[pivot_column], permutation[pivot_row] = permutation[pivot_row], permutation[pivot_column]
		}
		row_eliminated[pivot_row_id] = true

		if !math.is_finite(pivot_val) {
			return error('CSR LU factorization produced a non-finite pivot')
		}
		u_diag[pivot_row_id] = pivot_val

		// Separate U entries strictly right of pivot_column and compact pivot row's U list.
		piv_cols.clear()
		piv_vals.clear()
		mut p_cols := u_cols[pivot_row_id]
		mut p_vals := u_vals[pivot_row_id]
		mut p_write := 0
		for idx in 0 .. p_cols.len {
			c := p_cols[idx]
			v := p_vals[idx]
			if c > pivot_column && v != 0.0 {
				p_cols[p_write] = c
				p_vals[p_write] = v
				piv_cols << c
				piv_vals << v
				p_write++
			}
		}
		p_cols.trim(p_write)
		p_vals.trim(p_write)
		u_cols[pivot_row_id] = p_cols
		u_vals[pivot_row_id] = p_vals

		// Eliminate only rows that currently have an entry in pivot_column.
		for row_id in candidates {
			if row_eliminated[row_id] || seen_elim[row_id] == pivot_column {
				continue
			}
			seen_elim[row_id] = pivot_column

			mut r_cols := u_cols[row_id]
			mut r_vals := u_vals[row_id]
			mark_stamp++
			for idx in 0 .. r_cols.len {
				c := r_cols[idx]
				work[c] = r_vals[idx]
				work_mark[c] = mark_stamp
			}
			if work_mark[pivot_column] != mark_stamp || work[pivot_column] == 0.0 {
				continue
			}
			entry := work[pivot_column]
			multiplier := entry / pivot_val
			if !math.is_finite(multiplier) {
				return error('CSR LU factorization produced a non-finite multiplier')
			}
			l_cols[row_id] << pivot_column
			l_vals[row_id] << multiplier

			for k in 0 .. piv_cols.len {
				c := piv_cols[k]
				pv := piv_vals[k]
				if work_mark[c] == mark_stamp {
					updated := work[c] - multiplier * pv
					if !math.is_finite(updated) {
						return error('CSR LU factorization produced a non-finite value during elimination')
					}
					work[c] = updated
				} else {
					updated := -multiplier * pv
					if !math.is_finite(updated) {
						return error('CSR LU factorization produced a non-finite value during elimination')
					}
					if updated != 0.0 {
						work[c] = updated
						work_mark[c] = mark_stamp
						r_cols << c
						r_vals << updated
						col_rows[c] << row_id
					}
				}
			}

			mut w_idx := 0
			for idx in 0 .. r_cols.len {
				c := r_cols[idx]
				if c > pivot_column && work[c] != 0.0 {
					r_cols[w_idx] = c
					r_vals[w_idx] = work[c]
					w_idx++
				}
			}
			r_cols.trim(w_idx)
			r_vals.trim(w_idx)
			u_cols[row_id] = r_cols
			u_vals[row_id] = r_vals
		}
		col_rows[pivot_column] = []int{}
	}

	return &SparseLU{
		size:        n
		order:       order
		l_cols:      l_cols
		l_vals:      l_vals
		u_cols:      u_cols
		u_vals:      u_vals
		u_diag:      u_diag
		permutation: permutation
	}
}

fn (factor &SparseLU) entry(row int, column int) f64 {
	row_id := factor.order[row]
	if column < row {
		for idx, c in factor.l_cols[row_id] {
			if c == column {
				return factor.l_vals[row_id][idx]
			}
		}
		return 0.0
	}
	if column == row {
		return factor.u_diag[row_id]
	}
	for idx, c in factor.u_cols[row_id] {
		if c == column {
			return factor.u_vals[row_id][idx]
		}
	}
	return 0.0
}

// solve applies a previously computed sparse LU factorization to one right-hand
// side. The factorization can be reused for subsequent right-hand sides.
@[direct_array_access]
pub fn (factor &SparseLU) solve(b []f64) ![]f64 {
	if b.len != factor.size {
		return error('sparse LU right-hand side length ${b.len} ' +
			'does not match matrix size ${factor.size}')
	}
	for value in b {
		if !math.is_finite(value) {
			return error('sparse LU right-hand side must contain only finite values')
		}
	}

	mut solution := []f64{len: factor.size}
	for row in 0 .. factor.size {
		solution[row] = b[factor.permutation[row]]
	}
	for row in 0 .. factor.size {
		row_id := factor.order[row]
		cols := factor.l_cols[row_id]
		vals := factor.l_vals[row_id]
		mut value := solution[row]
		for k in 0 .. cols.len {
			value -= vals[k] * solution[cols[k]]
		}
		if !math.is_finite(value) {
			return error('sparse LU forward substitution produced a non-finite value')
		}
		solution[row] = value
	}
	for step in 0 .. factor.size {
		row := factor.size - step - 1
		row_id := factor.order[row]
		cols := factor.u_cols[row_id]
		vals := factor.u_vals[row_id]
		mut value := solution[row]
		for k in 0 .. cols.len {
			value -= vals[k] * solution[cols[k]]
		}
		diagonal := factor.u_diag[row_id]
		if diagonal == 0.0 {
			return error('sparse LU factorization has a zero diagonal at row ${row}')
		}
		solution[row] = value / diagonal
		if !math.is_finite(solution[row]) {
			return error('sparse LU back substitution produced a non-finite value')
		}
	}
	return solution
}

// solve_many applies a previously computed sparse LU factorization to several
// right-hand sides. Each right-hand side is solved independently, and the first
// failure aborts the batch with its index.
pub fn (factor &SparseLU) solve_many(rhs [][]f64) ![][]f64 {
	if rhs.len == 0 {
		return error('sparse LU solve_many requires at least one right-hand side')
	}
	mut solutions := [][]f64{cap: rhs.len}
	for index, b in rhs {
		solution := factor.solve(b) or {
			return error('sparse LU right-hand side ${index}: ${err.msg()}')
		}
		solutions << solution
	}
	return solutions
}
