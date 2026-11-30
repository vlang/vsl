module la

import math

fn csc_reference_matrix() !&CCMatrix[f64] {
	mut entries := Triplet.new[f64](3, 4, 7)
	entries.put(0, 0, 2.0)!
	entries.put(1, 0, -1.0)!
	entries.put(1, 2, 3.0)!
	entries.put(2, 1, 4.0)!
	entries.put(2, 2, -2.0)!
	entries.put(0, 3, 5.0)!
	entries.put(2, 3, 1.0)!
	return entries.to_cc()
}

fn test_csc_metadata_and_matvec() {
	matrix := csc_reference_matrix()!
	assert matrix.nnz() == 7
	rows, columns := matrix.size()
	assert rows == 3 && columns == 4
	vector := [f64(1.0), 2.0, -1.0, 0.5]
	result := matrix.matvec(vector) or {
		assert false, 'matvec failed: ${err}'
		return
	}
	assert result.len == 3
	assert math.abs(result[0] - (2.0 * 1.0 + 5.0 * 0.5)) < 1e-12
	assert math.abs(result[1] - (-1.0 * 1.0 + 3.0 * -1.0)) < 1e-12
	assert math.abs(result[2] - (4.0 * 2.0 + -2.0 * -1.0 + 1.0 * 0.5)) < 1e-12
}

fn test_csc_matches_csr_and_dense() {
	entries := csc_reference_matrix()!.to_csr()
	vector := [f64(1.0), 2.0, -1.0, 0.5]
	csc_result := csc_reference_matrix()!.matvec(vector)!
	csr_result := entries.matvec(vector)!
	for i in 0 .. csc_result.len {
		assert math.abs(csc_result[i] - csr_result[i]) < 1e-12
	}
	dense := csc_reference_matrix()!.to_dense()
	for row in 0 .. 3 {
		mut expected := 0.0
		for column in 0 .. 4 {
			expected += dense.get(row, column) * vector[column]
		}
		assert math.abs(expected - csc_result[row]) < 1e-12
	}
}

fn test_csc_rmatvec_matches_transpose_dense() {
	matrix := csc_reference_matrix()!
	vector := [f64(1.0), -2.0, 3.0]
	result := matrix.rmatvec(vector)!
	assert result.len == 4
	for column in 0 .. 4 {
		mut expected := 0.0
		for row in 0 .. 3 {
			expected += matrix.to_dense().get(row, column) * vector[row]
		}
		assert math.abs(expected - result[column]) < 1e-12
	}
}

fn test_csc_handles_empty_rows_and_columns() {
	mut entries := Triplet.new[f64](3, 3, 2)
	entries.put(0, 1, 7.0)!
	entries.put(2, 1, -3.0)!
	matrix := entries.to_cc()
	result := matrix.matvec([f64(1.0), 2.0, 3.0])!
	assert result == [f64(14.0), 0.0, -6.0]
}

fn test_csc_rejects_wrong_length_vector() {
	matrix := csc_reference_matrix()!
	matrix.matvec([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected a wrong-length vector to be rejected'
}

fn test_csc_rejects_non_finite_vector() {
	matrix := csc_reference_matrix()!
	matrix.rmatvec([f64(1.0), math.nan(), 3.0]) or {
		return
	}
	assert false, 'expected a non-finite vector to be rejected'
}

fn test_csc_rejects_out_of_range_row_index() {
	// Triplet.put validates its own indices, so a malformed CCMatrix has to be
	// built directly to exercise validate_cc_storage.
	matrix := &CCMatrix[f64]{
		m:   2
		n:   2
		nnz: 1
		p:   [0, 1, 1]
		i:   [5]
		x:   [f64(1.0)]
	}
	matrix.matvec([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected an out-of-range row index to be rejected'
}

fn test_csc_rejects_non_monotonic_column_pointers() {
	matrix := &CCMatrix[f64]{
		m:   2
		n:   2
		nnz: 2
		p:   [0, 2, 1]
		i:   [0, 1]
		x:   [f64(1.0), 2.0]
	}
	matrix.rmatvec([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected non-monotonic column pointers to be rejected'
}

fn test_csc_rejects_non_finite_values() {
	matrix := &CCMatrix[f64]{
		m:   2
		n:   2
		nnz: 1
		p:   [0, 1, 1]
		i:   [0]
		x:   [math.nan()]
	}
	matrix.matvec([f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected a non-finite matrix value to be rejected'
}
