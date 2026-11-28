module la

import math

const strassen_test_tol = 1e-9

fn strassen_test_matrix(n int, seed int) &Matrix[f64] {
	mut m := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			m.set(i, j, f64((i * (seed + 1) + j * (seed * 2 + 3)) % 97) / 100.0)
		}
	}
	return m
}

fn test_strassen_large_product_matches_naive() {
	n := 128
	a := strassen_test_matrix(n, 1)
	b := strassen_test_matrix(n, 2)
	mut c := a * b

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}

	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_strassen_fallback_cancellation_case() {
	n := 128
	mut a := Matrix.new[f64](n, n)
	mut b := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			a.set(i, j, 0.0)
			b.set(i, j, 0.0)
		}
	}
	a.set(0, 0, 1.0)
	a.set(64, 64, 1e16)
	b.set(0, 0, 1.0)
	b.set(64, 64, 1.0)

	mut c := a * b
	assert c.get(0, 0) == 1.0
	assert c.get(64, 64) == 1e16
}

fn test_strassen_fallback_non_finite_inputs() {
	n := 128
	mut a := strassen_test_matrix(n, 3)
	mut b := strassen_test_matrix(n, 4)
	a.set(0, 0, math.inf(1))
	mut c := a * b
	// The result must contain the propagated non-finite value rather than
	// crashing or silently dropping it.
	assert c.get(0, 0) != c.get(0, 0) || c.get(0, 0) == math.inf(1) || c.get(0, 0) == math.inf(-1)
}

// A scaled identity above the 1e150 safe range must keep the conventional
// path: Strassen's t1 = a11 + a22 addition overflows to infinity while the
// finite product is exactly the input matrix.
fn test_strassen_fallback_scaled_identity_overflow() {
	n := 128
	mut a := Matrix.new[f64](n, n)
	mut b := Matrix.new[f64](n, n)
	for i in 0 .. n {
		a.set(i, i, 1e308)
		b.set(i, i, 1.0)
	}
	assert !matrix_values_in_safe_range(a)

	mut c := Matrix.new[f64](n, n)
	matrix_matrix_mul(mut c, 1.0, a, b)
	for i in 0 .. n {
		assert c.get(i, i) == 1e308
	}
	mut off := 0.0
	for i in 0 .. n {
		for j in 0 .. n {
			if i != j {
				off += math.abs(c.get(i, j))
			}
		}
	}
	assert off == 0.0

	// The raw Strassen path overflows on this input, so the dispatch guard
	// above is load-bearing: without it the product would be infinite.
	mut raw := Matrix.new[f64](n, n)
	strassen_matrix_mul(mut raw, a, b)
	assert !matrix_values_finite(raw)
}

fn test_strassen_alpha_one_required() {
	a := Matrix.deep2([[1.0, 2.0], [3.0, 4.0]])
	b := Matrix.deep2([[5.0, 6.0], [7.0, 8.0]])
	mut c := Matrix.new[f64](2, 2)
	matrix_matrix_mul(mut c, 2.0, a, b)
	assert c.get(0, 0) == 38.0
	assert c.get(0, 1) == 44.0
	assert c.get(1, 0) == 86.0
	assert c.get(1, 1) == 100.0
}

// The alpha == 1.0 gate must hold at Strassen-eligible sizes too: a broken
// gate would feed alpha != 1 into strassen_flat, which scales nothing, and
// the result would come out unscaled relative to alpha*a*b.
fn test_strassen_skips_path_when_alpha_not_one() {
	n := 128
	a := strassen_test_matrix(n, 13)
	b := strassen_test_matrix(n, 14)
	mut c := Matrix.new[f64](n, n)
	matrix_matrix_mul(mut c, 2.0, a, b)

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, 2.0 * sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_strassen_direct_128_matches_reference() {
	n := 128
	a := strassen_test_matrix(n, 7)
	b := strassen_test_matrix(n, 8)
	mut c := Matrix.new[f64](n, n)
	strassen_matrix_mul(mut c, a, b)

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_strassen_direct_256_matches_reference() {
	n := 256
	a := strassen_test_matrix(n, 9)
	b := strassen_test_matrix(n, 10)
	mut c := Matrix.new[f64](n, n)
	strassen_matrix_mul(mut c, a, b)

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_strassen_direct_130_matches_reference() {
	n := 130
	a := strassen_test_matrix(n, 11)
	b := strassen_test_matrix(n, 12)
	mut c := Matrix.new[f64](n, n)
	strassen_matrix_mul(mut c, a, b)

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_strassen_odd_dimension_uses_blas() {
	n := 129
	a := strassen_test_matrix(n, 5)
	b := strassen_test_matrix(n, 6)
	mut c := a * b
	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

// Quadrant-uniform inputs pass every Strassen guard, yet the combine step
// cancels 6.4e295-scale subproducts down to a 1.92e272 result: without a
// forward-error check the naive reference and Strassen differ by ~2.8e8
// relative. The result check must discard the Strassen output and let the
// BLAS path reproduce the naive product.
fn test_strassen_discards_result_when_quadrant_cancellation_dominates() {
	n := 128
	half := n / 2
	mut a := Matrix.new[f64](n, n)
	mut b := Matrix.new[f64](n, n)
	for i in 0 .. half {
		for j in 0 .. half {
			a.set(i, j, 1e135)
			a.set(i, j + half, 1e135)
			a.set(i + half, j, 1e135)
			a.set(i + half, j + half, 1e147)
			b.set(i, j, 1e135)
			b.set(i, j + half, 1e135)
			b.set(i + half, j, 2e135)
			b.set(i + half, j + half, 1e147)
		}
	}
	// The inputs must genuinely take the Strassen entry path.
	assert matrix_values_finite(a) && matrix_values_finite(b)
	assert matrix_values_in_safe_range(a) && matrix_values_in_safe_range(b)
	assert matrix_dynamic_range_safe(a) && matrix_dynamic_range_safe(b)

	mut c := Matrix.new[f64](n, n)
	matrix_matrix_mul(mut c, 1.0, a, b)

	mut expected := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			mut sum := 0.0
			for k in 0 .. n {
				sum += a.get(i, k) * b.get(k, j)
			}
			expected.set(i, j, sum)
		}
	}
	for i in 0 .. n * n {
		scale := math.max(1.0, math.abs(expected.data[i]))
		assert math.abs(c.data[i] - expected.data[i]) <= strassen_test_tol * scale
	}
}

fn test_matrix_values_in_safe_range_rejects_nan_and_boundary() {
	mut m := Matrix.new[f64](1, 1)
	m.set(0, 0, 1e150)
	assert matrix_values_in_safe_range(m)
	m.set(0, 0, 1.1e150)
	assert !matrix_values_in_safe_range(m)
	m.set(0, 0, math.nan())
	assert !matrix_values_in_safe_range(m)
	assert !matrix_values_finite(m)
}

fn test_matrix_dynamic_range_safe_rejects_beyond_limit() {
	mut m := Matrix.new[f64](1, 2)
	m.set(0, 0, 1e15)
	m.set(0, 1, 1.0)
	assert matrix_dynamic_range_safe(m)
	m.set(0, 0, 1e15 + 1.0)
	assert !matrix_dynamic_range_safe(m)
}
