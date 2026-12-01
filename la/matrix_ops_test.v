module la

import math
import vsl.lapack

const matrix_tests_tol = 1e-12

fn tolerance_equal[T](data1 []T, data2 []T) bool {
	if data1.len != data2.len {
		return false
	}
	for i := 0; i < data1.len; i++ {
		if f64(math.abs(data1[i] - data2[i])) > matrix_tests_tol {
			return false
		}
	}
	return true
}

fn test_det() {
	mat_a := Matrix.deep2([
		[3.0, 8.0],
		[4.0, 6.0],
	])
	mut lu := mat_a.data.clone()
	mut pivots := []int{len: 2}
	assert lapack.dgetrf(2, 2, mut lu, 2, mut pivots) == 0
	assert pivots == [2, 2], 'row-major LAPACK pivots should be 1-based: ${pivots}'
	assert matrix_det(mat_a) == -14
	mat_b := Matrix.deep2([
		[6.0, 1.0, 1.0],
		[4.0, -2.0, 5.0],
		[2.0, 8.0, 7.0],
	])
	$if macos {
		assert math.tolerance(matrix_det(mat_b), -306, matrix_tests_tol)
	} $else {
		assert matrix_det(mat_b) == -306
	}
}

fn test_lapacke_pivot_buffers() {
	$if vsl_lapack_lapacke ? {
		mut lu := [0.0, 1.0, 1.0, 0.0]
		mut pivots := [0, 0]
		assert lapack.dgetrf(2, 2, mut lu, 2, mut pivots) == 0
		assert pivots == [2, 2]

		mut inverse := lu.clone()
		assert lapack.dgetri(2, mut inverse, 2, mut pivots) == 0
		assert tolerance_equal(inverse, [0.0, 1.0, 1.0, 0.0])

		mut a := [0.0, 1.0, 1.0, 0.0]
		mut solve_pivots := [0, 0, 9]
		mut b := [2.0, 1.0]
		assert lapack.dgesv(2, 1, mut a, 2, mut solve_pivots, mut b, 1) == 0
		assert solve_pivots == [2, 2, 9]
		assert b == [1.0, 2.0]
	}
}

fn test_matrix_inv_small() {
	// case 1
	mat1 := Matrix.deep2([
		[1.0, 0.0],
		[0.0, 1.0],
	])
	mut inv1 := Matrix.new[f64](2, 2)
	det1 := matrix_inv_small(mut inv1, mat1, matrix_tests_tol)
	assert tolerance_equal(mat1.data, inv1.data)
	assert math.abs(det1 - 1.0) <= matrix_tests_tol
	// case 2
	mat2 := Matrix.deep2([
		[2.0, 3.0],
		[3.0, 4.0],
	])
	ex2 := Matrix.deep2([
		[-4.0, 3.0],
		[3.0, -2.0],
	])
	mut inv2 := Matrix.new[f64](2, 2)
	det2 := matrix_inv_small(mut inv2, mat2, matrix_tests_tol)
	assert tolerance_equal(inv2.data, ex2.data)
	assert math.abs(det2 + 1.0) <= matrix_tests_tol
	// case 3
	mat3 := Matrix.deep2([
		[-2.0, 2.0, 0.0],
		[2.0, 1.0, 3.0],
		[-2.0, 4.0, -2.0],
	])
	ex3 := Matrix.deep2([
		[-7.0 / 12, 1.0 / 6, 1.0 / 4],
		[-1.0 / 12, 1.0 / 6, 1.0 / 4],
		[5.0 / 12, 1.0 / 6, -1.0 / 4],
	])
	mut inv3 := Matrix.new[f64](3, 3)
	det3 := matrix_inv_small(mut inv3, mat3, matrix_tests_tol)
	assert tolerance_equal(inv3.data, ex3.data)
	assert math.abs(det3 - 24.0) <= matrix_tests_tol
	// case 4
	mat4 := Matrix.deep2([[14.0]])
	ex4 := Matrix.deep2([[1.0 / 14]])
	mut inv4 := Matrix.new[f64](1, 1)
	det4 := matrix_inv_small(mut inv4, mat4, matrix_tests_tol)
	assert tolerance_equal(inv4.data, ex4.data)
	assert math.abs(det4 - 14.0) <= matrix_tests_tol
}

// rank (values-only dgesvd) and the pseudo-inverse of a non-square matrix
// (Jacobi least squares) in the pure-V build.
fn test_rank_uses_an_implemented_svd_in_pure_v_build() {
	$if !vsl_lapack_lapacke ? {
		a := Matrix.raw(3, 3, [1.0, 0, 0, 0, 1.0, 0, 0, 0, 0])
		assert rank(a, 1e-10) == 2
		b := Matrix.raw(3, 2, [1.0, 2.0, 2.0, 4.0, 3.0, 6.0])
		assert rank(b, 1e-10) == 1
	}
}

fn test_matrix_inv_pseudo_inverse_is_computed_in_pure_v_build() {
	$if !vsl_lapack_lapacke ? {
		mut a := Matrix.raw(3, 2, [1.0, 0, 0, 1.0, 0, 0])
		mut ai := Matrix.new[f64](2, 3)
		matrix_inv(mut ai, mut a, false)
		// pinv([[1,0],[0,1],[0,0]]) = [[1,0,0],[0,1,0]]
		expected := [1.0, 0, 0, 0, 1.0, 0]
		for i in 0 .. 2 {
			for j in 0 .. 3 {
				assert math.abs(ai.get(i, j) - expected[i * 3 + j]) < 1e-12
			}
		}
	}
}

fn test_matrix_svd_pure_v_reconstructs_tall_and_wide() {
	for dims in [[3, 2], [2, 3], [4, 4], [1, 3], [5, 1]] {
		m := dims[0]
		n := dims[1]
		mut raw := []f64{len: m * n}
		for i in 0 .. m * n {
			raw[i] = f64((i * 7 + 3) % 11) - 4.5 + 0.25 * f64(i)
		}
		mut a := Matrix.raw(m, n, raw.clone())
		k := if m < n { m } else { n }
		mut s := []f64{len: k}
		mut u := Matrix.new[f64](m, m)
		mut vt := Matrix.new[f64](n, n)
		matrix_svd(mut s, mut u, mut vt, mut a, true)
		for i in 1 .. k {
			assert s[i - 1] >= s[i]
		}
		for i in 0 .. m {
			for j in 0 .. n {
				mut acc := 0.0
				for l in 0 .. k {
					acc += u.get(i, l) * s[l] * vt.get(l, j)
				}
				assert math.abs(acc - raw[i * n + j]) < 1e-12
			}
		}
	}
}
