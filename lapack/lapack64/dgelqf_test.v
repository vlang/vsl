module lapack64

import math

fn to_row_major(values [][]f64) []f64 {
	rows := values.len
	columns := values[0].len
	mut a := []f64{len: rows * columns}
	for i in 0 .. rows {
		for j in 0 .. columns {
			a[i * columns + j] = values[i][j]
		}
	}
	return a
}

fn transposed_values(values [][]f64) [][]f64 {
	rows := values.len
	columns := values[0].len
	mut result := [][]f64{len: columns}
	for i in 0 .. columns {
		mut row := []f64{len: rows}
		for j in 0 .. rows {
			row[j] = values[j][i]
		}
		result[i] = row
	}
	return result
}

fn test_dgelqf_matches_dgeqrf_on_transpose() {
	matrices := [
		[[f64(4.0), -2.0, 1.0, 3.0], [1.0, 5.0, -3.0, 2.0], [-2.0, 1.0, 6.0, -1.0]],
		[[f64(3.0), 1.0, -2.0], [2.0, -4.0, 5.0], [1.0, 0.5, 2.0], [-1.0, 3.0, 1.0]],
	]
	for values in matrices {
		m := values.len
		n := values[0].len
		k := math.min(m, n)
		mut a := to_row_major(values)
		mut tau := []f64{len: k}
		mut work := []f64{len: m}
		dgelqf(m, n, mut a, n, mut tau, mut work, work.len)

		mut at := to_row_major(transposed_values(values))
		mut tau_qr := []f64{len: k}
		mut work_qr := []f64{len: n * 32 + 1}
		dgeqrf(n, m, mut at, m, mut tau_qr, mut work_qr, work_qr.len)

		for index in 0 .. k {
			assert math.abs(tau[index] - tau_qr[index]) < 1e-14, 'tau mismatch at ${index}'
		}
		// The L factor of A equals the transpose of the R factor of A^T.
		for i in 0 .. m {
			for j in 0 .. n {
				if j <= i {
					left := a[i * n + j]
					right := at[j * m + i]
					assert math.abs(left - right) < 1e-13, 'L[${i},${j}]=${left} R[${j},${i}]=${right}'
				}
			}
		}
	}
}

fn test_dgelqf_workspace_query() {
	mut a := []f64{len: 6}
	mut tau := []f64{len: 2}
	mut work := []f64{len: 1}
	dgelqf(3, 2, mut a, 2, mut tau, mut work, -1)
	assert work[0] == 3.0
}

fn test_dgelqf_quick_return() {
	mut a := []f64{}
	mut tau := []f64{}
	mut work := []f64{len: 1}
	dgelqf(0, 0, mut a, 1, mut tau, mut work, 1)
	assert work[0] == 1.0
}
