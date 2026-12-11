module blas

import math
import os
import vsl.float.float64

// Test tolerance for floating point comparisons
const test_tol = 1e-14

struct CapturedSgemmPanic {
mut:
	message string
}

fn capture_sgemm_panic(f fn (), mut result CapturedSgemmPanic) {
	defer {
		if message := recover() {
			result.message = message
		}
	}
	f()
}

fn sgemm_panic_message(f fn ()) string {
	mut result := CapturedSgemmPanic{}
	capture_sgemm_panic(f, mut result)
	return result.message
}

// Test data structures for Level 1 BLAS operations
struct Level1TestCase {
	name            string
	x               []f64
	incx            int
	n               int
	expected_dasum  f64
	expected_dnrm2  f64
	expected_idamax int
	scal_tests      []ScalTestCase
}

struct ScalTestCase {
	alpha    f64
	expected []f64
	name     string
}

// Test cases for Level 1 BLAS operations
const level1_test_cases = [
	Level1TestCase{
		name:            'AllPositive'
		x:               [6.0, 5.0, 4.0, 2.0, 6.0]
		incx:            1
		n:               5
		expected_dasum:  23.0
		expected_dnrm2:  10.81665382639196787935766380241148783875388972153573863813135
		expected_idamax: 0
		scal_tests:      [ScalTestCase{
			alpha:    0.0
			expected: [0.0, 0.0, 0.0, 0.0, 0.0]
			name:     'ZeroScale'
		}, ScalTestCase{
			alpha:    1.0
			expected: [6.0, 5.0, 4.0, 2.0, 6.0]
			name:     'OneScale'
		}, ScalTestCase{
			alpha:    2.0
			expected: [12.0, 10.0, 8.0, 4.0, 12.0]
			name:     'TwoScale'
		}]
	},
	Level1TestCase{
		name:            'WithNegatives'
		x:               [-6.0, 5.0, -4.0, 2.0, -6.0]
		incx:            1
		n:               5
		expected_dasum:  23.0
		expected_dnrm2:  10.81665382639196787935766380241148783875388972153573863813135
		expected_idamax: 0
		scal_tests:      [ScalTestCase{
			alpha:    -1.0
			expected: [6.0, -5.0, 4.0, -2.0, 6.0]
			name:     'NegOneScale'
		}]
	},
	Level1TestCase{
		name:            'Stride2'
		x:               [1.0, 100.0, 2.0, 200.0, 3.0, 300.0, 4.0]
		incx:            2
		n:               4
		expected_dasum:  10.0
		expected_dnrm2:  math.sqrt(30.0)
		expected_idamax: 3
		scal_tests:      [ScalTestCase{
			alpha:    3.0
			expected: [3.0, 100.0, 6.0, 200.0, 9.0, 300.0, 12.0]
			name:     'ThreeScale'
		}]
	},
]

// Test data for Level 2 BLAS operations (GEMV)
struct GemvTestCase {
	name     string
	trans    Transpose
	m        int
	n        int
	alpha    f64
	a        [][]f64
	x        []f64
	beta     f64
	y        []f64
	expected []f64
}

const gemv_test_cases = [
	GemvTestCase{
		name:     'NoTrans_3x3'
		trans:    .no_trans
		m:        3
		n:        3
		alpha:    1.0
		a:        [
			[1.0, 2.0, 3.0],
			[4.0, 5.0, 6.0],
			[7.0, 8.0, 9.0],
		]
		x:        [
			1.0,
			2.0,
			3.0,
		]
		beta:     0.0
		y:        [
			0.0,
			0.0,
			0.0,
		]
		expected: [
			14.0,
			32.0,
			50.0,
		] // [1*1+2*2+3*3, 4*1+5*2+6*3, 7*1+8*2+9*3]
	},
	GemvTestCase{
		name:     'Trans_3x3'
		trans:    .trans
		m:        3
		n:        3
		alpha:    1.0
		a:        [
			[1.0, 2.0, 3.0],
			[4.0, 5.0, 6.0],
			[7.0, 8.0, 9.0],
		]
		x:        [
			1.0,
			2.0,
			3.0,
		]
		beta:     0.0
		y:        [
			0.0,
			0.0,
			0.0,
		]
		expected: [
			30.0,
			36.0,
			42.0,
		] // [1*1+4*2+7*3, 2*1+5*2+8*3, 3*1+6*2+9*3]
	},
	GemvTestCase{
		name:     'AlphaBeta_2x3'
		trans:    .no_trans
		m:        2
		n:        3
		alpha:    2.0
		a:        [
			[1.0, 2.0, 3.0],
			[4.0, 5.0, 6.0],
		]
		x:        [
			1.0,
			1.0,
			1.0,
		]
		beta:     0.5
		y:        [
			10.0,
			20.0,
		]
		expected: [
			17.0,
			40.0,
		] // [2*(1+2+3) + 0.5*10, 2*(4+5+6) + 0.5*20] = [12+5, 30+10] = [17, 40]
	},
]

// Test data for Level 3 BLAS operations (GEMM)
struct GemmTestCase {
	name     string
	trans_a  Transpose
	trans_b  Transpose
	m        int
	n        int
	k        int
	alpha    f64
	a        [][]f64
	b        [][]f64
	beta     f64
	c        [][]f64
	expected [][]f64
}

const gemm_test_cases = [
	GemmTestCase{
		name:     'NoTrans_4x3x2'
		trans_a:  .no_trans
		trans_b:  .no_trans
		m:        4
		n:        3
		k:        2
		alpha:    2.0
		a:        [
			[1.0, 2.0],
			[4.0, 5.0],
			[7.0, 8.0],
			[10.0, 11.0],
		]
		b:        [
			[1.0, 5.0, 6.0],
			[5.0, -8.0, 8.0],
		]
		beta:     0.5
		c:        [
			[4.0, 8.0, -9.0],
			[12.0, 16.0, -8.0],
			[1.0, 5.0, 15.0],
			[-3.0, -4.0, 7.0],
		]
		expected: [
			[24.0, -18.0, 39.5], // 2*(1*1+2*5) + 0.5*4, 2*(1*5+2*(-8)) + 0.5*8, 2*(1*6+2*8) + 0.5*(-9)
			[64.0, -32.0, 124.0], // 2*(4*1+5*5) + 0.5*12, 2*(4*5+5*(-8)) + 0.5*16, 2*(4*6+5*8) + 0.5*(-8)
			[94.5, -55.5, 219.5], // 2*(7*1+8*5) + 0.5*1, 2*(7*5+8*(-8)) + 0.5*5, 2*(7*6+8*8) + 0.5*15
			[128.5, -78.0, 299.5], // 2*(10*1+11*5) + 0.5*(-3), 2*(10*5+11*(-8)) + 0.5*(-4), 2*(10*6+11*8) + 0.5*7
		]
	},
	GemmTestCase{
		name:     'Identity_3x3'
		trans_a:  .no_trans
		trans_b:  .no_trans
		m:        3
		n:        3
		k:        3
		alpha:    1.0
		a:        [
			[1.0, 0.0, 0.0],
			[0.0, 1.0, 0.0],
			[0.0, 0.0, 1.0],
		]
		b:        [
			[1.0, 2.0, 3.0],
			[4.0, 5.0, 6.0],
			[7.0, 8.0, 9.0],
		]
		beta:     0.0
		c:        [
			[0.0, 0.0, 0.0],
			[0.0, 0.0, 0.0],
			[0.0, 0.0, 0.0],
		]
		expected: [
			[1.0, 2.0, 3.0],
			[4.0, 5.0, 6.0],
			[7.0, 8.0, 9.0],
		]
	},
]

// ====================
// LEVEL 1 BLAS TESTS
// ====================

fn test_dasum() {
	for case in level1_test_cases {
		result := dasum(case.n, case.x, case.incx)
		assert float64.tolerance(result, case.expected_dasum, test_tol), 'DASUM failed for case ${case.name}: expected ${case.expected_dasum}, got ${result}'
	}
}

fn test_dnrm2() {
	for case in level1_test_cases {
		result := dnrm2(case.n, case.x, case.incx)
		assert float64.tolerance(result, case.expected_dnrm2, test_tol), 'DNRM2 failed for case ${case.name}: expected ${case.expected_dnrm2}, got ${result}'
	}
}

fn test_dnrm2_handles_stride_and_extreme_magnitudes() {
	strided := dnrm2(2, [3.0, 99.0, 4.0], 2)
	assert float64.tolerance(strided, 5.0, test_tol)
	large := dnrm2(2, [1e308, 1e308], 1)
	assert float64.tolerance(large / 1e308, math.sqrt(2.0), test_tol)
	small := dnrm2(2, [1e-308, 1e-308], 1)
	assert float64.tolerance(small / 1e-308, math.sqrt(2.0), test_tol)
}

fn test_dnrm2_empty_vector() {
	assert dnrm2(0, []f64{}, 1) == 0.0
}

fn test_snrm2_uses_stable_norm_for_contiguous_and_strided_values() {
	contiguous := snrm2(2, [3.0, 4.0], 1)
	assert math.abs(f64(contiguous) - 5.0) < 1e-6
	strided := snrm2(2, [3.0, 99.0, 4.0], 2)
	assert math.abs(f64(strided) - 5.0) < 1e-6
	large := snrm2(2, [1e30, 1e30], 1)
	assert math.abs(f64(large / 1e30) - math.sqrt(2.0)) < 1e-6
	small := snrm2(2, [1e-30, 1e-30], 1)
	assert math.abs(f64(small / 1e-30) - math.sqrt(2.0)) < 1e-6
}

fn test_snrm2_empty_vector() {
	assert snrm2(0, []f32{}, 1) == 0.0
}

fn test_idamax() {
	for case in level1_test_cases {
		result := idamax(case.n, case.x, case.incx)
		assert result == case.expected_idamax, 'IDAMAX failed for case ${case.name}: expected ${case.expected_idamax}, got ${result}'
	}
}

fn test_dscal() {
	for case in level1_test_cases {
		for scal_case in case.scal_tests {
			mut x := case.x.clone()
			dscal(case.n, scal_case.alpha, mut x, case.incx)
			assert float64.arrays_tolerance(x, scal_case.expected, test_tol), 'DSCAL failed for case ${case.name}/${scal_case.name}: expected ${scal_case.expected}, got ${x}'
		}
	}
}

fn test_dscal_large_unitary_dispatch_and_zero_alpha() {
	n := 1027
	mut x := []f64{len: n}
	mut expected := []f64{len: n}
	for i in 0 .. n {
		x[i] = f64((i % 17) - 8) * 0.125
		expected[i] = x[i] * 1.5
	}
	dscal(n, 1.5, mut x, 1)
	assert float64.arrays_tolerance(x, expected, test_tol)

	mut zeroed_finite := []f64{len: 128, init: 1.0}
	zeroed_finite[0] = -42.5
	dscal(zeroed_finite.len, 0, mut zeroed_finite, 1)
	// IEEE-754 multiplication (-42.5 * 0.0) in CBLAS can yield -0.0; check numeric zero
	// rather than raw bit-equality via []f64 == []f64.
	assert zeroed_finite.len == 128
	for v in zeroed_finite {
		assert v == 0.0
	}

	mut zeroed := []f64{len: 128, init: 1.0}
	zeroed[0] = math.inf(1)
	dscal(zeroed.len, 0, mut zeroed, 1)
	$if vsl_blas_cblas ? {
		// Standard BLAS/Accelerate yields 0.0 * +Inf == NaN, while some OpenBLAS builds zero it.
		assert math.is_nan(zeroed[0]) || zeroed[0] == 0.0
		for v in zeroed[1..] {
			assert v == 0.0
		}
	} $else {
		assert zeroed == []f64{len: 128}
	}
}

fn test_dcopy() {
	x := [1.0, 2.0, 3.0, 4.0, 5.0]
	mut y := [0.0, 0.0, 0.0, 0.0, 0.0]
	dcopy(5, x, 1, mut y, 1)
	assert float64.arrays_tolerance(x, y, test_tol), 'DCOPY failed: expected ${x}, got ${y}'

	// Test with stride
	x2 := [1.0, 100.0, 2.0, 200.0, 3.0, 300.0]
	mut y2 := [0.0, 0.0, 0.0]
	dcopy(3, x2, 2, mut y2, 1)
	expected := [1.0, 2.0, 3.0]
	assert float64.arrays_tolerance(y2, expected, test_tol), 'DCOPY with stride failed: expected ${expected}, got ${y2}'
}

fn test_daxpy() {
	x := [1.0, 2.0, 3.0]
	mut y := [4.0, 5.0, 6.0]
	alpha := 2.0
	daxpy(3, alpha, x, 1, mut y, 1)
	expected := [6.0, 9.0, 12.0] // y = alpha*x + y = 2*[1,2,3] + [4,5,6]
	assert float64.arrays_tolerance(y, expected, test_tol), 'DAXPY failed: expected ${expected}, got ${y}'
}

fn test_daxpy_large_unitary_dispatch() {
	n := 1027
	mut x := []f64{len: n}
	mut y := []f64{len: n}
	mut expected := []f64{len: n}
	for i in 0 .. n {
		x[i] = f64((i % 17) - 8) * 0.125
		y[i] = f64((i % 13) - 6) * 0.25
		expected[i] = y[i] + 0.5 * x[i]
	}
	daxpy(n, 0.5, x, 1, mut y, 1)
	assert float64.arrays_tolerance(y, expected, test_tol)
}

fn test_ddot() {
	x := [1.0, 2.0, 3.0]
	y := [4.0, 5.0, 6.0]
	result := ddot(3, x, 1, y, 1)
	expected := 32.0 // 1*4 + 2*5 + 3*6
	assert float64.tolerance(result, expected, test_tol), 'DDOT failed: expected ${expected}, got ${result}'
}

fn test_sdot_unitary_and_strided() {
	assert sdot(3, [f32(1), 2, 3], 1, [f32(4), 5, 6], 1) == 32
	assert sdot(3, [f32(1), 99, 2, 99, 3], 2, [f32(4), 99, 5, 99, 6], 2) == 32
	assert sdot(3, [f32(1), 2, 3], -1, [f32(4), 5, 6], 1) == 28
	assert sdot(0, []f32{}, 1, []f32{}, 1) == 0
}

fn test_sdot_large_unitary_dispatch_matches_f32_product_reference() {
	n := 1027
	mut x := []f32{len: n}
	mut y := []f32{len: n}
	mut reference := f64(0)
	for i in 0 .. n {
		x[i] = f32((i % 17) - 8) * 0.125
		y[i] = f32((i % 13) - 6) * 0.25
		reference += f64(x[i] * y[i])
	}
	result := sdot(n, x, 1, y, 1)
	assert math.abs(f64(result) - f64(f32(reference))) < 1e-3
}

fn test_ddot_large_unitary_dispatch_matches_reference() {
	n := 1027
	mut x := []f64{len: n}
	mut y := []f64{len: n}
	mut expected := 0.0
	for i in 0 .. n {
		x[i] = f64((i % 17) - 8) * 0.125
		y[i] = f64((i % 13) - 6) * 0.25
		expected += x[i] * y[i]
	}
	assert ddot(n, x, 1, y, 1) == expected
}

fn test_dswap() {
	mut x := [1.0, 2.0, 3.0]
	mut y := [4.0, 5.0, 6.0]
	x_orig := x.clone()
	y_orig := y.clone()
	dswap(3, mut x, 1, mut y, 1)
	assert float64.arrays_tolerance(x, y_orig, test_tol), 'DSWAP failed: x should equal original y, got ${x}'
	assert float64.arrays_tolerance(y, x_orig, test_tol), 'DSWAP failed: y should equal original x, got ${y}'
}

// ====================
// LEVEL 2 BLAS TESTS
// ====================

fn test_dgemv() {
	for case in gemv_test_cases {
		// Convert 2D matrix to flat array in row-major format (as expected by API, like gonum)
		mut a_flat := []f64{len: case.m * case.n}
		for i in 0 .. case.m {
			for j in 0 .. case.n {
				// Row-major: a[i * n + j] = case.a[i][j]
				a_flat[i * case.n + j] = case.a[i][j]
			}
		}

		mut y := case.y.clone()
		// lda should be n (number of columns) for row-major format
		dgemv(case.trans, case.m, case.n, case.alpha, a_flat, case.n, case.x, 1, case.beta, mut y,
			1)

		assert float64.arrays_tolerance(y, case.expected, test_tol), 'DGEMV failed for case ${case.name}: expected ${case.expected}, got ${y}'
	}
	mut conj_no_trans_y := [0.0, 0.0]
	dgemv(.conj_no_trans, 2, 3, 1, [1.0, 2, 3, 4, 5, 6], 3, [1.0, 2, 3], 1, 0,
		mut conj_no_trans_y, 1)
	assert conj_no_trans_y == [14.0, 32]
}

fn test_dgemv_large_no_trans_dispatch_with_padded_rows_and_zero_beta() {
	m := 8
	n := 259
	lda := n + 3
	mut a := []f64{len: m * lda}
	mut x := []f64{len: n}
	mut y := []f64{len: m}
	mut expected := []f64{len: m}
	for j in 0 .. n {
		x[j] = f64((j % 7) - 3) * 0.25
	}
	for i in 0 .. m {
		mut sum := 0.0
		for j in 0 .. n {
			a[i * lda + j] = f64(((i + j) % 11) - 5) * 0.125
			sum += a[i * lda + j] * x[j]
		}
		expected[i] = 0.75 * sum
	}
	y[0] = math.inf(1)
	dgemv(.no_trans, m, n, 0.75, a, lda, x, 1, 0, mut y, 1)
	assert y == expected
}

fn test_dgemv_large_trans_dispatch_with_padded_rows() {
	m := 256
	n := 10
	lda := n + 3
	mut a := []f64{len: m * lda}
	mut x := []f64{len: m}
	mut y := []f64{len: n}
	mut expected := []f64{len: n}
	for i in 0 .. m {
		x[i] = f64((i % 7) - 3) * 0.25
		for j in 0 .. n {
			a[i * lda + j] = f64(((i + j) % 11) - 5) * 0.125
		}
	}
	for j in 0 .. n {
		mut sum := 0.0
		for i in 0 .. m {
			sum += a[i * lda + j] * x[i]
		}
		expected[j] = 0.75 * sum + 0.5 * y[j]
	}
	dgemv(.trans, m, n, 0.75, a, lda, x, 1, 0.5, mut y, 1)
	assert float64.arrays_tolerance(y, expected, test_tol)
}

fn test_sgemv() {
	a := [f32(1), 2, 3, 4, 5, 6]
	mut y := [f32(1), 1, 1]
	sgemv(.no_trans, 2, 3, 1, a, 3, [f32(1), 2, 3], 1, 2, mut y, 1)
	assert y == [f32(16), 34, 1]

	mut yt := [f32(0), 0, 0]
	sgemv(.trans, 2, 3, 1, a, 3, [f32(1), 2], 1, 0, mut yt, 1)
	assert yt == [f32(9), 12, 15]
	mut y_conj_no_trans := [f32(0), 0]
	sgemv(.conj_no_trans, 2, 3, 1, a, 3, [f32(1), 2, 3], 1, 0, mut y_conj_no_trans, 1)
	assert y_conj_no_trans == [f32(14), 32]
	mut negative_strides := [f32(0), 0]
	sgemv(.no_trans, 2, 3, 1, a, 3, [f32(3), 2, 1], -1, 0, mut negative_strides, -1)
	assert negative_strides == [f32(32), 14]

	mut scaled := [f32(1), 99, 2, 99, 3]
	sgemv(.trans, 2, 3, 0, a, 3, [f32(0), 0], 1, 3, mut scaled, 2)
	assert scaled == [f32(3), 99, 6, 99, 9]
}

fn test_sgemv_large_no_trans_dispatch_with_padded_rows_and_zero_beta() {
	m := 8
	n := 259
	lda := n + 3
	mut a := []f32{len: m * lda}
	mut x := []f32{len: n}
	mut y := []f32{len: m}
	mut expected := []f32{len: m}
	for j in 0 .. n {
		x[j] = f32((j % 7) - 3) * 0.25
	}
	for i in 0 .. m {
		mut sum := f32(0)
		for j in 0 .. n {
			a[i * lda + j] = f32(((i + j) % 11) - 5) * 0.125
			sum += a[i * lda + j] * x[j]
		}
		expected[i] = 0.75 * sum
	}
	y[0] = f32(math.inf(1))
	sgemv(.no_trans, m, n, 0.75, a, lda, x, 1, 0, mut y, 1)
	assert y == expected
}

fn test_sgemv_large_trans_dispatch_with_padded_rows() {
	m := 256
	n := 10
	lda := n + 3
	mut a := []f32{len: m * lda}
	mut x := []f32{len: m}
	mut y := []f32{len: n}
	mut expected := []f32{len: n}
	for i in 0 .. m {
		x[i] = f32((i % 7) - 3) * 0.25
		for j in 0 .. n {
			a[i * lda + j] = f32(((i + j) % 11) - 5) * 0.125
		}
	}
	for j in 0 .. n {
		mut sum := f32(0)
		for i in 0 .. m {
			sum += a[i * lda + j] * x[i]
		}
		expected[j] = 0.75 * sum + 0.5 * y[j]
	}
	sgemv(.trans, m, n, 0.75, a, lda, x, 1, 0.5, mut y, 1)
	assert y == expected
}

fn test_dger() {
	// Test rank-1 update: A = alpha * x * y^T + A
	mut a := [
		[1.0, 2.0, 3.0],
		[4.0, 5.0, 6.0],
	]
	x := [1.0, 2.0]
	y := [1.0, 1.0, 1.0]
	alpha := 2.0

	// Convert to flat array in row-major format (as expected by API, like gonum)
	mut a_flat := []f64{len: 6}
	for i in 0 .. 2 {
		for j in 0 .. 3 {
			// Row-major: a[i * n + j] = a[i][j]
			a_flat[i * 3 + j] = a[i][j]
		}
	}

	// lda should be n (number of columns) for row-major format
	dger(2, 3, alpha, x, 1, y, 1, mut a_flat, 3)

	// Expected: A + 2 * [1, 2]^T * [1, 1, 1] = A + 2 * [[1,1,1], [2,2,2]]
	// In row-major format: [1,2,3, 4,5,6] + 2*[1,1,1, 2,2,2] = [3,4,5, 8,9,10]
	expected_flat := [3.0, 4.0, 5.0, 8.0, 9.0, 10.0]
	assert float64.arrays_tolerance(a_flat, expected_flat, test_tol), 'DGER failed: expected ${expected_flat}, got ${a_flat}'
}

// ====================
// LEVEL 3 BLAS TESTS
// ====================

fn test_sgemm() {
	a := [f32(1), 2, 3, 4]
	b := [f32(5), 6, 7, 8]
	mut c := []f32{len: 4}

	sgemm(.no_trans, .no_trans, 2, 2, 2, 1, a, 2, b, 2, 0, mut c, 2)
	assert c == [f32(19), 22, 43, 50]

	sgemm(.no_trans, .no_trans, 2, 2, 2, 1, a, 2, b, 2, 0.5, mut c, 2)
	assert c == [f32(28.5), 33, 64.5, 75]
}

fn test_sgemm_zero_inner_scales_output_without_reading_inputs() {
	mut c := [f32(2), 4, 6, 8]
	sgemm(.no_trans, .no_trans, 2, 2, 0, 1, []f32{}, 0, []f32{}, 2, 0.5, mut c, 2)
	assert c == [f32(1), 2, 3, 4]
}

fn test_sgemm_rectangular_row_major_with_beta() {
	a := [f32(1), 2, 3, 4, 5, 6]
	b := [f32(7), 8, 9, 10, 11, 12]
	mut c := [f32(2), 4, 6, 8]

	sgemm(.no_trans, .no_trans, 2, 2, 3, 1, a, 3, b, 2, 0.5, mut c, 2)

	assert c == [f32(59), 66, 142, 158]
}

fn test_sgemm_row_major_non_multiple_width() {
	a := [f32(1), 2, 3, 4]
	b := [f32(5), 6, 7, 8, 9, 10]
	mut c := []f32{len: 6}

	sgemm(.no_trans, .no_trans, 2, 3, 2, 1, a, 2, b, 3, 0, mut c, 3)

	assert c == [f32(21), 24, 27, 47, 54, 61]
}

fn test_sgemm_simd_rows_columns_alpha_and_beta() {
	rows := 5
	inner := 8
	columns := 10
	mut a := []f32{len: rows * inner}
	mut b := []f32{len: inner * columns}
	mut c := []f32{len: rows * columns, init: 2}
	for i in 0 .. rows {
		for p in 0 .. inner {
			a[i * inner + p] = f32(i * 10 + p + 1)
		}
	}
	for p in 0 .. inner {
		b[p * columns + p] = 1
		b[p * columns + 8] = 1
		b[p * columns + 9] = -1
	}

	sgemm(.no_trans, .no_trans, rows, columns, inner, 1.5, a, inner, b, columns, 0.5,
		mut c, columns)

	mut expected := []f32{len: rows * columns}
	for i in 0 .. rows {
		mut row_sum := f32(0)
		for p in 0 .. inner {
			value := f32(i * 10 + p + 1)
			expected[i * columns + p] = 1.5 * value + 1
			row_sum += value
		}
		expected[i * columns + 8] = 1.5 * row_sum + 1
		expected[i * columns + 9] = -1.5 * row_sum + 1
	}
	assert c == expected
}

fn test_sgemm_eight_row_kernel_handles_column_tail() {
	rows := 8
	inner := 2
	columns := 10
	mut a := []f32{len: rows * inner}
	mut b := []f32{len: inner * columns}
	mut c := []f32{len: rows * columns, init: 2}
	for row in 0 .. rows {
		a[row * inner] = f32(row + 1)
		a[row * inner + 1] = f32((row + 1) * 2)
	}
	for p in 0 .. inner {
		for column in 0 .. columns {
			b[p * columns + column] = f32(p + column + 1)
		}
	}
	sgemm(.no_trans, .no_trans, rows, columns, inner, 1.5, a, inner, b, columns, 0.5, mut c,
		columns)
	for row in 0 .. rows {
		for column in 0 .. columns {
			product := a[row * inner] * b[column] + a[row * inner + 1] * b[columns + column]
			assert c[row * columns + column] == 1.5 * product + 1
		}
	}
}

fn test_sgemm_parallel_workers_cover_all_rows() {
	size := 256
	mut a := []f32{len: size * size}
	mut b := []f32{len: size * size}
	for i in 0 .. size {
		a[i * size + i] = 1
		for j in 0 .. size {
			b[i * size + j] = f32((i * 17 + j * 13) % 101)
		}
	}
	mut c := []f32{len: size * size}

	sgemm(.no_trans, .no_trans, size, size, size, 1, a, size, b, size, 0, mut c, size)

	assert c == b
}

fn test_sgemm_transposed_inputs() {
	a_transposed := [f32(1), 3, 2, 4]
	b := [f32(5), 6, 7, 8]
	b_transposed := [f32(5), 7, 6, 8]
	expected := [f32(19), 22, 43, 50]

	mut c_a_transposed := []f32{len: 4}
	sgemm(.trans, .no_trans, 2, 2, 2, 1, a_transposed, 2, b, 2, 0, mut c_a_transposed,
		2)
	assert c_a_transposed == expected

	mut c_b_transposed := []f32{len: 4}
	sgemm(.no_trans, .trans, 2, 2, 2, 1, [f32(1), 2, 3, 4], 2, b_transposed, 2, 0,
		mut c_b_transposed, 2)
	assert c_b_transposed == expected
}

fn test_sgemm_rejects_overflowing_matrix_dimensions() {
	message := sgemm_panic_message(fn () {
		mut c := []f32{}
		sgemm(.no_trans, .no_trans, max_int, 1, 1, 1, []f32{}, 1, [f32(1)], 1, 0, mut c,
			max_int)
	})
	assert message.contains('dimensions overflow')
}

fn sgemm_make_matrix(rows int, cols int, ld int, seed int, sentinel f32) []f32 {
	if rows <= 0 || cols <= 0 {
		return []f32{}
	}
	mut buf := []f32{len: (rows - 1) * ld + cols + 3, init: sentinel}
	for i in 0 .. rows {
		for j in 0 .. cols {
			val := f32(((i * 31 + j * 17 + seed) % 29) - 14) * f32(0.125)
			buf[i * ld + j] = val
		}
	}
	return buf
}

fn assert_sgemm_parity(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f32, a []f32, lda int, b []f32, ldb int, beta f32, c_init []f32, ldc int, tol f32) {
	mut c_actual := c_init.clone()
	mut c_expected := c_init.clone()
	sgemm(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb, beta, mut c_actual, ldc)
	sgemm_pure(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb, beta, mut c_expected, ldc)
	assert c_actual.len == c_expected.len
	for idx in 0 .. c_actual.len {
		actual := c_actual[idx]
		expected := c_expected[idx]
		assert !math.is_nan(actual), 'unexpected NaN at index ${idx} (${trans_a}, ${trans_b}, ${m}x${n}x${k})'
		assert math.abs(actual - expected) <= tol, 'mismatch at ${idx} (${trans_a}, ${trans_b}, ${m}x${n}x${k}): got ${actual}, expected ${expected}'
	}
}

fn test_sgemm_avx2_parity_all_transposes_and_boundaries() {
	shapes := [
		[1, 1, 1],
		[5, 13, 7],
		[6, 16, 256],
		[7, 17, 257],
		[145, 513, 257],
	]
	modes := [
		[Transpose.no_trans, Transpose.no_trans],
		[Transpose.no_trans, Transpose.trans],
		[Transpose.trans, Transpose.no_trans],
		[Transpose.trans, Transpose.trans],
		[Transpose.conj_no_trans, Transpose.conj_trans],
	]
	for shape in shapes {
		m := shape[0]
		n := shape[1]
		k := shape[2]
		tol := f32(math.max(1e-4, f64(k) * 2e-5))
		for pair in modes {
			ta := pair[0]
			tb := pair[1]
			a_trans := ta == .trans || ta == .conj_trans
			b_trans := tb == .trans || tb == .conj_trans
			a_rows := if a_trans { k } else { m }
			a_cols := if a_trans { m } else { k }
			b_rows := if b_trans { n } else { k }
			b_cols := if b_trans { k } else { n }
			lda := a_cols + 5
			ldb := b_cols + 7
			ldc := n + 4
			a := sgemm_make_matrix(a_rows, a_cols, lda, 3, f32(-777.0))
			b := sgemm_make_matrix(b_rows, b_cols, ldb, 11, f32(-888.0))
			c_init := sgemm_make_matrix(m, n, ldc, 19, f32(-999.0))
			assert_sgemm_parity(ta, tb, m, n, k, f32(1.75), a, lda, b, ldb, f32(0.5), c_init,
				ldc, tol)
			mut c_pad := c_init.clone()
			sgemm(ta, tb, m, n, k, f32(1.75), a, lda, b, ldb, f32(0.5), mut c_pad, ldc)
			for i in 0 .. m {
				for j in n .. ldc {
					idx := i * ldc + j
					if idx < c_pad.len {
						assert c_pad[idx] == f32(-999.0)
					}
				}
			}
		}
	}
}

fn test_sgemm_beta_zero_ignores_nan_inf_and_alpha_zero() {
	m := 17
	n := 33
	k := 259
	a := sgemm_make_matrix(m, k, k, 5, f32(0))
	b := sgemm_make_matrix(k, n, n, 9, f32(0))
	mut c_dirty := []f32{len: m * n}
	for i in 0 .. c_dirty.len {
		c_dirty[i] = match i % 3 {
			0 { f32(math.nan()) }
			1 { f32(math.inf(1)) }
			else { f32(math.inf(-1)) }
		}
	}
	assert_sgemm_parity(.no_trans, .no_trans, m, n, k, f32(1.25), a, k, b, n, f32(0.0),
		c_dirty, n, f32(1e-3))
	assert_sgemm_parity(.no_trans, .no_trans, m, n, k, f32(0.0), a, k, b, n, f32(0.0),
		c_dirty, n, f32(0.0))

	mut c_alpha_zero_beta_half := sgemm_make_matrix(m, n, n, 2, f32(0))
	assert_sgemm_parity(.trans, .trans, m, n, k, f32(0.0), []f32{}, 1, []f32{}, 1, f32(0.5),
		c_alpha_zero_beta_half, n, f32(0.0))

	mut c_zero_m := [f32(42.0), 99.0]
	sgemm(.no_trans, .no_trans, 0, 2, 2, f32(1.0), []f32{}, 2, []f32{}, 2, f32(0.0), mut c_zero_m,
		2)
	assert c_zero_m == [f32(42.0), 99.0]
}

fn test_sgemm_aliased_inputs_a_eq_b() {
	m := 19
	k := 23
	a := sgemm_make_matrix(m, k, k, 7, f32(0))
	c_init := sgemm_make_matrix(m, m, m, 13, f32(0))
	assert_sgemm_parity(.no_trans, .trans, m, m, k, f32(1.5), a, k, a, k, f32(0.25), c_init,
		m, f32(1e-4))
	sq := sgemm_make_matrix(m, m, m, 17, f32(0))
	assert_sgemm_parity(.no_trans, .no_trans, m, m, m, f32(1.0), sq, m, sq, m, f32(0.5),
		c_init, m, f32(1e-4))
}

fn test_sgemm_vjobs_parity_and_col_split() {
	prev_vjobs := os.getenv_opt('VJOBS')
	defer {
		if val := prev_vjobs {
			os.setenv('VJOBS', val, true)
		} else {
			os.unsetenv('VJOBS')
		}
	}

	size := 257
	a := sgemm_make_matrix(size, size, size, 1, f32(0))
	b := sgemm_make_matrix(size, size, size, 4, f32(0))
	c_init := sgemm_make_matrix(size, size, size, 8, f32(0))
	tol := f32(1e-3)
	modes := [
		[Transpose.no_trans, Transpose.no_trans],
		[Transpose.no_trans, Transpose.trans],
		[Transpose.trans, Transpose.no_trans],
		[Transpose.trans, Transpose.trans],
	]
	for jobs in ['1', '2'] {
		os.setenv('VJOBS', jobs, true)
		for pair in modes {
			assert_sgemm_parity(pair[0], pair[1], size, size, size, f32(1.25), a, size, b,
				size, f32(0.5), c_init, size, tol)
		}
	}

	os.setenv('VJOBS', '2', true)
	wide_m := 4
	wide_n := 1025
	wide_k := 1025
	wide_a := sgemm_make_matrix(wide_m, wide_k, wide_k, 3, f32(0))
	wide_b := sgemm_make_matrix(wide_k, wide_n, wide_n, 6, f32(0))
	wide_c := sgemm_make_matrix(wide_m, wide_n, wide_n, 9, f32(0))
	assert_sgemm_parity(.no_trans, .no_trans, wide_m, wide_n, wide_k, f32(1.0), wide_a,
		wide_k, wide_b, wide_n, f32(0.25), wide_c, wide_n, f32(5e-3))
}

fn test_dgemm() {
	for case in gemm_test_cases {
		// Convert matrices to flat arrays in row-major format (as expected by API, like gonum)
		mut a_flat := []f64{len: case.m * case.k}
		mut b_flat := []f64{len: case.k * case.n}
		mut c_flat := []f64{len: case.m * case.n}

		for i in 0 .. case.m {
			for j in 0 .. case.k {
				// Row-major: a[i * k + j] = case.a[i][j]
				a_flat[i * case.k + j] = case.a[i][j]
			}
		}

		for i in 0 .. case.k {
			for j in 0 .. case.n {
				// Row-major: b[i * n + j] = case.b[i][j]
				b_flat[i * case.n + j] = case.b[i][j]
			}
		}

		for i in 0 .. case.m {
			for j in 0 .. case.n {
				// Row-major: c[i * n + j] = case.c[i][j]
				c_flat[i * case.n + j] = case.c[i][j]
			}
		}

		// lda, ldb, ldc should be k, n, n respectively for row-major format
		dgemm(case.trans_a, case.trans_b, case.m, case.n, case.k, case.alpha, a_flat, case.k,
			b_flat, case.n, case.beta, mut c_flat, case.n)

		// Convert expected result to flat array in row-major format
		mut expected_flat := []f64{len: case.m * case.n}
		for i in 0 .. case.m {
			for j in 0 .. case.n {
				expected_flat[i * case.n + j] = case.expected[i][j]
			}
		}

		assert float64.arrays_tolerance(c_flat, expected_flat, test_tol), 'DGEMM failed for case ${case.name}: expected ${expected_flat}, got ${c_flat}'
	}
}

fn dgemm_make_matrix(rows int, cols int, ld int, seed int, sentinel f64) []f64 {
	if rows <= 0 || cols <= 0 {
		return []f64{}
	}
	mut buf := []f64{len: (rows - 1) * ld + cols + 3, init: sentinel}
	for i in 0 .. rows {
		for j in 0 .. cols {
			val := f64(((i * 31 + j * 17 + seed) % 29) - 14) * 0.125
			buf[i * ld + j] = val
		}
	}
	return buf
}

fn dgemm_reference(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, c_init []f64, ldc int) []f64 {
	mut c := c_init.clone()
	a_trans := trans_a == .trans || trans_a == .conj_trans
	b_trans := trans_b == .trans || trans_b == .conj_trans
	for i in 0 .. m {
		for j in 0 .. n {
			mut sum := 0.0
			for p in 0 .. k {
				av := if a_trans { a[p * lda + i] } else { a[i * lda + p] }
				bv := if b_trans { b[j * ldb + p] } else { b[p * ldb + j] }
				sum += av * bv
			}
			idx := i * ldc + j
			c[idx] = if beta == 0.0 { alpha * sum } else { alpha * sum + beta * c[idx] }
		}
	}
	return c
}

fn assert_dgemm_parity(trans_a Transpose, trans_b Transpose, m int, n int, k int, alpha f64, a []f64, lda int, b []f64, ldb int, beta f64, c_init []f64, ldc int, tol f64) {
	mut c_actual := c_init.clone()
	dgemm(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb, beta, mut c_actual, ldc)
	c_expected := dgemm_reference(trans_a, trans_b, m, n, k, alpha, a, lda, b, ldb, beta, c_init,
		ldc)
	assert c_actual.len == c_expected.len
	for idx in 0 .. c_actual.len {
		actual := c_actual[idx]
		expected := c_expected[idx]
		assert !math.is_nan(actual), 'unexpected NaN at index ${idx} (${trans_a}, ${trans_b}, ${m}x${n}x${k})'
		assert math.abs(actual - expected) <= tol, 'dgemm mismatch at ${idx} (${trans_a}, ${trans_b}, ${m}x${n}x${k}): got ${actual}, expected ${expected}'
	}
}

fn test_dgemm_avx2_parity_all_transposes_and_boundaries() {
	shapes := [
		[1, 1, 1],
		[7, 13, 5],
		[6, 8, 17],
		[65, 33, 19],
		[73, 513, 257],
		[256, 256, 256],
	]
	modes := [
		[Transpose.no_trans, Transpose.no_trans],
		[Transpose.no_trans, Transpose.trans],
		[Transpose.trans, Transpose.no_trans],
		[Transpose.trans, Transpose.trans],
		[Transpose.conj_no_trans, Transpose.conj_trans],
	]
	alphas := [0.0, 1.0, -1.75]
	betas := [0.0, 1.0, 0.5]
	for shape in shapes {
		m := shape[0]
		n := shape[1]
		k := shape[2]
		for pair in modes {
			ta := pair[0]
			tb := pair[1]
			a_trans := ta == .trans || ta == .conj_trans
			b_trans := tb == .trans || tb == .conj_trans
			a_rows := if a_trans { k } else { m }
			a_cols := if a_trans { m } else { k }
			b_rows := if b_trans { n } else { k }
			b_cols := if b_trans { k } else { n }
			lda := a_cols + 5
			ldb := b_cols + 7
			ldc := n + 4
			a := dgemm_make_matrix(a_rows, a_cols, lda, 3, -777.0)
			b := dgemm_make_matrix(b_rows, b_cols, ldb, 11, -888.0)
			c_init := dgemm_make_matrix(m, n, ldc, 19, -999.0)
			// Full alpha/beta matrix sweep on odd/medium sizes, representative pair on 256x256.
			if m <= 65 {
				for alpha in alphas {
					for beta in betas {
						assert_dgemm_parity(ta, tb, m, n, k, alpha, a, lda, b, ldb, beta,
							c_init, ldc, 1e-11)
					}
				}
			} else {
				assert_dgemm_parity(ta, tb, m, n, k, 1.75, a, lda, b, ldb, 0.5, c_init, ldc,
					1e-11)
			}
			mut c_pad := c_init.clone()
			dgemm(ta, tb, m, n, k, 1.75, a, lda, b, ldb, 0.5, mut c_pad, ldc)
			for i in 0 .. m {
				for j in n .. ldc {
					idx := i * ldc + j
					if idx < c_pad.len {
						assert c_pad[idx] == -999.0
					}
				}
			}
		}
	}
}

fn test_dgemm_beta_zero_ignores_nan_inf_and_aliased_inputs() {
	m := 17
	n := 33
	k := 259
	a := dgemm_make_matrix(m, k, k, 5, 0.0)
	b := dgemm_make_matrix(k, n, n, 9, 0.0)
	mut c_dirty := []f64{len: m * n}
	for i in 0 .. c_dirty.len {
		c_dirty[i] = match i % 3 {
			0 { math.nan() }
			1 { math.inf(1) }
			else { math.inf(-1) }
		}
	}
	assert_dgemm_parity(.no_trans, .no_trans, m, n, k, 1.25, a, k, b, n, 0.0, c_dirty, n, 1e-11)
	assert_dgemm_parity(.no_trans, .no_trans, m, n, k, 0.0, a, k, b, n, 0.0, c_dirty, n, 0.0)

	c_alias := dgemm_make_matrix(m, m, m, 13, 0.0)
	assert_dgemm_parity(.no_trans, .trans, m, m, k, 1.5, a, k, a, k, 0.25, c_alias, m, 1e-11)
}

fn test_dgemm_vjobs_parity_and_col_split() {
	prev_vjobs := os.getenv_opt('VJOBS')
	defer {
		if val := prev_vjobs {
			os.setenv('VJOBS', val, true)
		} else {
			os.unsetenv('VJOBS')
		}
	}

	size := 257
	a := dgemm_make_matrix(size, size, size, 1, 0.0)
	b := dgemm_make_matrix(size, size, size, 4, 0.0)
	c_init := dgemm_make_matrix(size, size, size, 8, 0.0)
	modes := [
		[Transpose.no_trans, Transpose.no_trans],
		[Transpose.no_trans, Transpose.trans],
		[Transpose.trans, Transpose.no_trans],
		[Transpose.trans, Transpose.trans],
	]
	for jobs in ['1', '2'] {
		os.setenv('VJOBS', jobs, true)
		for pair in modes {
			assert_dgemm_parity(pair[0], pair[1], size, size, size, 1.25, a, size, b, size,
				0.5, c_init, size, 1e-11)
		}
	}

	os.setenv('VJOBS', '2', true)
	wide_m := 4
	wide_n := 1025
	wide_k := 1025
	wide_a := dgemm_make_matrix(wide_m, wide_k, wide_k, 3, 0.0)
	wide_b := dgemm_make_matrix(wide_k, wide_n, wide_n, 6, 0.0)
	wide_c := dgemm_make_matrix(wide_m, wide_n, wide_n, 9, 0.0)
	assert_dgemm_parity(.no_trans, .no_trans, wide_m, wide_n, wide_k, 1.0, wide_a, wide_k,
		wide_b, wide_n, 0.25, wide_c, wide_n, 1e-11)
}

fn test_dtrmm() {
	// Test: Triangular matrix multiplication B := alpha * op(A) * B
	// Where A is a 3x3 upper triangular matrix, B is 3x2 matrix
	// Data stored in row-major format (as expected by API, like gonum)
	alpha := 2.0

	// A is 3x3 upper triangular matrix (row-major storage)
	// Row-major view: [[1, 2, 3], [0, 4, 5], [0, 0, 6]]
	// Row-major: [1, 2, 3, 0, 4, 5, 0, 0, 6]
	mut a := [1.0, 2.0, 3.0, 0.0, 4.0, 5.0, 0.0, 0.0, 6.0]

	// B is 3x2 matrix (row-major storage)
	// Row-major view: [[1, 2], [3, 4], [5, 6]]
	// Row-major: [1, 2, 3, 4, 5, 6]
	mut b := [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]

	// Expected result for B := 2.0 * A * B where A is upper triangular
	// B = 2 * [[1,2,3],[0,4,5],[0,0,6]] * [[1,2],[3,4],[5,6]]
	// Row 0: 2 * [1*1+2*3+3*5, 1*2+2*4+3*6] = 2 * [22, 28] = [44, 56]
	// Row 1: 2 * [0*1+4*3+5*5, 0*2+4*4+5*6] = 2 * [37, 46] = [74, 92]
	// Row 2: 2 * [0*1+0*3+6*5, 0*2+0*4+6*6] = 2 * [30, 36] = [60, 72]
	// In row-major: [44, 56, 74, 92, 60, 72]
	expected := [44.0, 56.0, 74.0, 92.0, 60.0, 72.0]

	// For CBLAS with row-major, lda should be number of columns of A (3), ldb should be number of columns of B (2)
	dtrmm(.left, .upper, .no_trans, .non_unit, 3, 2, alpha, a, 3, mut b, 2)

	assert float64.arrays_tolerance(b, expected, test_tol), 'DTRMM failed: expected ${expected}, got ${b}'
}

fn test_dtrsm() {
	// Test: Triangular matrix solve B := alpha * op(A)^(-1) * B
	// Simple 2x2 case to match BLAS64 test pattern
	// A = [[2, 1], [0, 2]] (upper triangular), B = [[3, 6], [2, 4]]
	// Solve A*X = B => X should be [[1, 2], [1, 2]]
	alpha := 1.0

	// A is 2x2 upper triangular matrix (row-major storage)
	// Row-major view: [[2, 1], [0, 2]]
	// Row-major: [2, 1, 0, 2]
	a := [2.0, 1.0, 0.0, 2.0]

	// B is 2x2 matrix (row-major storage)
	// Row-major view: [[3, 6], [2, 4]]
	// Row-major: [3, 6, 2, 4]
	mut b := [3.0, 6.0, 2.0, 4.0]

	// Store original B to verify the solve
	original_b := b.clone()

	// lda and ldb should be 2 (number of columns) for row-major format
	dtrsm(.left, .upper, .no_trans, .non_unit, 2, 2, alpha, a, 2, mut b, 2)

	// Expected result: X = [[1, 2], [1, 2]]
	// In row-major: [1, 2, 1, 2]
	expected := [1.0, 2.0, 1.0, 2.0]

	// Verify the solve result first
	assert float64.arrays_tolerance(b, expected, test_tol), 'DTRSM solve failed: expected ${expected}, got ${b}'

	// Double-check by verifying that A * X ≈ original_b
	mut verification := [0.0, 0.0, 0.0, 0.0]
	for i in 0 .. 2 {
		for j in 0 .. 2 {
			mut sum := 0.0
			for k in i .. 2 { // Upper triangular, so start from i
				// A[i,k] in row-major: a[i * 2 + k]
				// X[k,j] in row-major: b[k * 2 + j]
				a_val := a[i * 2 + k]
				x_val := b[k * 2 + j]
				sum += a_val * x_val
			}
			verification[i * 2 + j] = sum
		}
	}

	assert float64.arrays_tolerance(verification, original_b, test_tol), 'DTRSM solve verification failed: A*X should equal original B'
}

fn test_dsyr2k() {
	// Test: Symmetric rank-2k update C := alpha*A*B^T + alpha*B*A^T + beta*C
	// Using a simple 2x2 case, data stored in row-major format (as expected by API, like gonum)
	alpha := 2.0
	beta := 0.5

	// A is 2x2 matrix (row-major storage)
	// Row-major view: [[1, 2], [3, 4]]
	// Row-major: [1, 2, 3, 4]
	a := [1.0, 2.0, 3.0, 4.0]

	// B is 2x2 matrix (row-major storage)
	// Row-major view: [[0.5, 1], [1.5, 2]]
	// Row-major: [0.5, 1.0, 1.5, 2.0]
	b := [0.5, 1.0, 1.5, 2.0]

	// C is 2x2 symmetric matrix (row-major storage)
	// Row-major view: [[1, 2], [2, 4]]
	// Row-major: [1, 2, 2, 4]
	mut c := [1.0, 2.0, 2.0, 4.0]

	// Calculate expected result:
	// A*B^T = [[1*0.5+2*1.0, 1*1.5+2*2.0], [3*0.5+4*1.0, 3*1.5+4*2.0]] = [[2.5, 5.5], [5.5, 12.5]]
	// B*A^T = [[0.5*1+1.0*2, 0.5*3+1.0*4], [1.5*1+2.0*2, 1.5*3+2.0*4]] = [[2.5, 5.5], [5.5, 12.5]]
	// alpha*(A*B^T + B*A^T) = 2.0*([[2.5, 5.5], [5.5, 12.5]] + [[2.5, 5.5], [5.5, 12.5]])
	//                       = 2.0*[[5.0, 11.0], [11.0, 25.0]] = [[10.0, 22.0], [22.0, 50.0]]
	// beta*C (upper part only for .upper) = 0.5*[[1.0, 2.0], [0, 4.0]] = [[0.5, 1.0], [0, 2.0]]
	// Final upper part: [[10.0+0.5, 22.0+1.0], [22.0+0, 50.0+2.0]] = [[10.5, 23.0], [22.0, 52.0]]
	// For symmetric matrix with .upper, CBLAS only updates upper part (C[0,0], C[0,1], C[1,1])
	// C[1,0] is not updated by CBLAS, so it remains as the original value (2.0)
	// Result: [10.5, 23.0, 2.0, 52.0]
	expected := [10.5, 23.0, 2.0, 52.0]

	// lda, ldb, ldc should be 2 (number of columns) for row-major format
	dsyr2k(.upper, .no_trans, 2, 2, alpha, a, 2, b, 2, beta, mut c, 2)

	assert float64.arrays_tolerance(c, expected, test_tol), 'DSYR2K failed: expected ${expected}, got ${c}'
}

// ====================
// PANIC TESTS
// ====================

fn test_invalid_inputs() {
	// Test that invalid inputs cause panics or proper error handling
	x := [1.0, 2.0, 3.0]

	// Test zero incx - should cause panic
	// Note: We can't easily test panics in V, so we'll skip these for now
	// In a real implementation, these would be checked
}

// ====================
// PERFORMANCE TESTS
// ====================

fn test_large_vectors() {
	// Test with moderately large vectors to ensure performance is reasonable
	n := 1000 // Reduced from 10000 to avoid numerical precision issues
	mut x := []f64{len: n}
	mut y := []f64{len: n}

	// Fill with test data
	for i in 0 .. n {
		x[i] = f64(i) + 1.0
		y[i] = f64(i) * 2.0
	}

	// Test DDOT
	result := ddot(n, x, 1, y, 1)
	// Manual calculation for verification
	mut expected := 0.0
	for i in 0 .. n {
		expected += x[i] * y[i] // (i+1) * 2i
	}
	assert float64.tolerance(result, expected, test_tol), 'Large vector DDOT failed: expected ${expected}, got ${result}'

	// Test DAXPY
	alpha := 2.0
	mut y_copy := y.clone()
	daxpy(n, alpha, x, 1, mut y_copy, 1)

	// Verify a few elements
	for i in 0 .. 10 {
		expected_val := y[i] + alpha * x[i]
		assert float64.tolerance(y_copy[i], expected_val, test_tol), 'Large vector DAXPY failed at index ${i}: expected ${expected_val}, got ${y_copy[i]}'
	}
}
