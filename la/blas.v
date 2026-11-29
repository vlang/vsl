module la

import vsl.blas
import math

#include <math.h>

fn C.fma(a f64, b f64, c f64) f64

/*
* vector_rms_error returns the scaled root-mean-square of the difference between two vectors
 * with components normalised by a scaling factor
 *                __________________________
 *               /     ————              2
 *              /  1   \    /  error[i]  \
 *   rms =  \  /  ———  /    | —————————— |
 *           \/    N   ———— \  scale[i]  /
 *
 *   error[i] = |u[i] - v[i]|
 *
 *   scale[i] = a + m*|s[i]|
*/
// vector_rms_error exposes this operation as part of the public API.
pub fn vector_rms_error[T Numeric](u []T, v []T, a T, m T, s []T) T {
	mut rms := T(0)
	for i in 0 .. u.len {
		scale := a + m * math.abs(s[i])
		err := math.abs(u[i] - v[i])
		rms += err * err / (scale * scale)
	}
	return T(math.sqrt(f64(rms) / f64(u.len)))
}

// vector_dot returns the dot product between two vectors:
// s := u・v
pub fn vector_dot[T Numeric](u []T, v []T) T {
	$if T is f64 {
		mut res := T(0)
		cutoff := 150
		if u.len <= cutoff {
			for i in 0 .. u.len {
				res += u[i] * v[i]
			}
			return res
		}
		return blas.ddot(u.len, u, 1, v, 1)
	} $else {
		mut res := T(0)
		for i in 0 .. u.len {
			res += u[i] * v[i]
		}
		return res
	}
}

// vector_sum_accurate uses Neumaier compensation for finite reductions and
// preserves ordinary IEEE results if an input or intermediate is non-finite.
fn vector_sum_naive_f64(u []f64) f64 {
	mut sum := 0.0
	for value in u {
		sum += value
	}
	return sum
}

pub fn vector_sum_accurate(u []f64) f64 {
	mut sum := 0.0
	mut correction := 0.0
	for value in u {
		if !math.is_finite(value) {
			return vector_sum_naive_f64(u)
		}
		next := sum + value
		if !math.is_finite(next) {
			return vector_sum_naive_f64(u)
		}
		if math.abs(sum) >= math.abs(value) {
			correction += (sum - next) + value
		} else {
			correction += (value - next) + sum
		}
		if !math.is_finite(correction) {
			return vector_sum_naive_f64(u)
		}
		sum = next
	}
	result := sum + correction
	return if math.is_finite(result) { result } else { vector_sum_naive_f64(u) }
}

// vector_dot_accurate computes an f64 dot product with compensated accumulation.
// The inputs must have the same length. This prioritizes accuracy over BLAS
// throughput and preserves ordinary IEEE results for non-finite intermediates.
fn vector_dot_naive_f64(u []f64, v []f64) f64 {
	mut sum := 0.0
	for i, left in u {
		sum += left * v[i]
	}
	return sum
}

pub fn vector_dot_accurate(u []f64, v []f64) !f64 {
	if u.len != v.len {
		return error('vector_dot_accurate requires vectors with the same length')
	}
	mut sum := 0.0
	mut correction := 0.0
	for i, left in u {
		right := v[i]
		product := left * right
		if !math.is_finite(product) {
			return vector_dot_naive_f64(u, v)
		}
		// FMA recovers the rounding error from finite products.
		product_error := C.fma(left, right, -product)
		next := sum + product
		if !math.is_finite(next) {
			return vector_dot_naive_f64(u, v)
		}
		if math.abs(sum) >= math.abs(product) {
			correction += (sum - next) + product
		} else {
			correction += (product - next) + sum
		}
		if !math.is_finite(correction) {
			return vector_dot_naive_f64(u, v)
		}
		sum = next
		next_product_error := sum + product_error
		if !math.is_finite(next_product_error) {
			return vector_dot_naive_f64(u, v)
		}
		if math.abs(sum) >= math.abs(product_error) {
			correction += (sum - next_product_error) + product_error
		} else {
			correction += (product_error - next_product_error) + sum
		}
		if !math.is_finite(correction) {
			return vector_dot_naive_f64(u, v)
		}
		sum = next_product_error
	}
	result := sum + correction
	return if math.is_finite(result) { result } else { vector_dot_naive_f64(u, v) }
}

// vector_sum_accurate_f32 improves f32 summation with an f64 Neumaier accumulator.
// It falls back to ordinary f32 accumulation when an IEEE non-finite
// intermediate would otherwise be hidden by the wider accumulator.
fn vector_sum_naive_f32(values []f32) f32 {
	mut sum := f32(0)
	for value in values {
		sum += value
	}
	return sum
}

pub fn vector_sum_accurate_f32(values []f32) f32 {
	mut sum := f64(0)
	mut correction := f64(0)
	for value in values {
		wide_value := f64(value)
		if !math.is_finite(wide_value) {
			return vector_sum_naive_f32(values)
		}
		next := sum + wide_value
		if !math.is_finite(next) || !math.is_finite(f64(f32(next))) {
			return vector_sum_naive_f32(values)
		}
		if math.abs(sum) >= math.abs(wide_value) {
			correction += (sum - next) + wide_value
		} else {
			correction += (wide_value - next) + sum
		}
		if !math.is_finite(correction) {
			return vector_sum_naive_f32(values)
		}
		sum = next
	}
	result := sum + correction
	result_f32 := f32(result)
	return if math.is_finite(result) && math.is_finite(f64(result_f32)) {
		result_f32
	} else {
		vector_sum_naive_f32(values)
	}
}

// vector_dot_accurate_f32 improves f32 dot products using exact f64 products
// of the f32 inputs and compensated f64 accumulation. It does not promise
// correctly rounded results for arbitrary vector lengths. The inputs must
// have equal lengths. It falls back to ordinary f32 accumulation when a
// non-finite f32 intermediate occurs.
fn vector_dot_naive_f32(u []f32, v []f32) f32 {
	mut sum := f32(0)
	for i, left in u {
		sum += left * v[i]
	}
	return sum
}

pub fn vector_dot_accurate_f32(u []f32, v []f32) !f32 {
	if u.len != v.len {
		return error('vector_dot_accurate_f32 requires vectors with the same length')
	}
	mut sum := f64(0)
	mut correction := f64(0)
	for i, left in u {
		right := v[i]
		f32_product := left * right
		if !math.is_finite(f64(f32_product)) {
			return vector_dot_naive_f32(u, v)
		}
		product := f64(left) * f64(right)
		next := sum + product
		if !math.is_finite(next) || !math.is_finite(f64(f32(next))) {
			return vector_dot_naive_f32(u, v)
		}
		if math.abs(sum) >= math.abs(product) {
			correction += (sum - next) + product
		} else {
			correction += (product - next) + sum
		}
		if !math.is_finite(correction) {
			return vector_dot_naive_f32(u, v)
		}
		sum = next
	}
	result := sum + correction
	result_f32 := f32(result)
	return if math.is_finite(result) && math.is_finite(f64(result_f32)) {
		result_f32
	} else {
		vector_dot_naive_f32(u, v)
	}
}

// vector_add adds the scaled components of two vectors
// res := alpha⋅u + beta⋅v   ⇒   result[i] := alpha⋅u[i] + beta⋅v[i]
pub fn vector_add[T Numeric](alpha T, u []T, beta T, v []T) []T {
	$if T is f64 {
		mut res := []f64{len: v.len}
		n := u.len
		cutoff := 150
		if beta == 1 && n > cutoff {
			res = v.clone()
			blas.daxpy(n, alpha, u, 1, mut res, 1)
			return res
		}
		m := n % 4
		for i in 0 .. m {
			res[i] = alpha * u[i] + beta * v[i]
		}
		for i := m; i < n; i += 4 {
			res[i + 0] = alpha * u[i + 0] + beta * v[i + 0]
			res[i + 1] = alpha * u[i + 1] + beta * v[i + 1]
			res[i + 2] = alpha * u[i + 2] + beta * v[i + 2]
			res[i + 3] = alpha * u[i + 3] + beta * v[i + 3]
		}
		return res
	} $else {
		mut res := []T{len: v.len}
		n := u.len
		m := n % 4
		for i in 0 .. m {
			res[i] = alpha * u[i] + beta * v[i]
		}
		for i := m; i < n; i += 4 {
			res[i + 0] = alpha * u[i + 0] + beta * v[i + 0]
			res[i + 1] = alpha * u[i + 1] + beta * v[i + 1]
			res[i + 2] = alpha * u[i + 2] + beta * v[i + 2]
			res[i + 3] = alpha * u[i + 3] + beta * v[i + 3]
		}
		return res
	}
}

// vector_max_diff returns the maximum absolute difference between two vectors
// maxdiff = max(|u - v|)
pub fn vector_max_diff[T Numeric](u []T, v []T) T {
	mut maxdiff := math.abs(u[0] - v[0])
	for i := 1; i < u.len; i++ {
		diff := math.abs(u[i] - v[i])
		if diff > maxdiff {
			maxdiff = diff
		}
	}
	return maxdiff
}

// vector_scale_abs creates a "scale" vector using the absolute value of another vector
// scale := a + m ⋅ |x|     ⇒      scale[i] := a + m ⋅ |x[i]|
pub fn vector_scale_abs[T Numeric](a T, m T, x []T) []T {
	mut scale := []T{len: x.len}
	for i in 0 .. x.len {
		scale[i] = a + m * math.abs(x[i])
	}
	return scale
}

// matrix_vector_mul returns the matrix-vector multiplication
//
// v = alpha⋅a⋅u    ⇒    vi = alpha * aij * uj
//
pub fn matrix_vector_mul[T Numeric](alpha T, a &Matrix[T], u []T) []T {
	$if T is f64 {
		mut v := []f64{len: a.m}
		if a.m < 9 && a.n < 9 {
			for i in 0 .. a.m {
				v[i] = T(0)
				for j := 0; j < a.n; j++ {
					v[i] += alpha * a.get(i, j) * u[j]
				}
			}
			return v
		}
		blas.dgemv(.no_trans, a.m, a.n, alpha, a.data, a.n, u, 1, 0.0, mut v, 1)
		return v
	} $else {
		mut v := []T{len: a.m}
		for i in 0 .. a.m {
			v[i] = T(0)
			for j := 0; j < a.n; j++ {
				v[i] += alpha * a.get(i, j) * u[j]
			}
		}
		return v
	}
}

// matrix_tr_vector_mul returns the transpose(matrix)-vector multiplication
//
// v = alpha⋅aᵀ⋅u    ⇒    vi = alpha * aji * uj = alpha * uj * aji
//
pub fn matrix_tr_vector_mul[T Numeric](alpha T, a &Matrix[T], u []T) []T {
	$if T is f64 {
		mut v := []f64{len: a.n}
		if a.m < 9 && a.n < 9 {
			for i in 0 .. a.n {
				v[i] = T(0)
				for j := 0; j < a.m; j++ {
					v[i] += alpha * a.get(j, i) * u[j]
				}
			}
			return v
		}
		blas.dgemv(.trans, a.m, a.n, alpha, a.data, a.n, u, 1, 0.0, mut v, 1)
		return v
	} $else {
		mut v := []T{len: a.n}
		for i in 0 .. a.n {
			v[i] = T(0)
			for j := 0; j < a.m; j++ {
				v[i] += alpha * a.get(j, i) * u[j]
			}
		}
		return v
	}
}

// vector_vector_tr_mul returns the matrix = vector-transpose(vector) multiplication
// (e.g. dyadic product)
//
// a = alpha⋅u⋅vᵀ    ⇒    aij = alpha * ui * vj
//
pub fn vector_vector_tr_mul[T Numeric](alpha T, u []T, v []T) &Matrix[T] {
	$if T is f64 {
		mut m := Matrix.new[f64](u.len, v.len)
		if m.m < 9 && m.n < 9 {
			for i in 0 .. m.m {
				for j in 0 .. m.n {
					m.set(i, j, alpha * u[i] * v[j])
				}
			}
			return m
		}
		mut a := []f64{len: u.len * v.len}
		blas.dger(m.m, m.n, alpha, u, 1, v, 1, mut a, math.max(m.m, m.n))
		return Matrix.raw(u.len, v.len, a)
	} $else {
		mut m := Matrix.new[T](u.len, v.len)

		for i in 0 .. m.m {
			for j in 0 .. m.n {
				m.set(i, j, alpha * u[i] * v[j])
			}
		}
		return m
	}
}

// matrix_vector_mul_add returns the matrix-vector multiplication with addition
//
// v += alpha⋅a⋅u    ⇒    vi += alpha * aij * uj
//
pub fn matrix_vector_mul_add(alpha f64, a &Matrix[f64], u []f64) []f64 {
	mut v := []f64{len: a.m}
	blas.dgemv(.no_trans, a.m, a.n, alpha, a.data, a.n, u, 1, 1.0, mut v, 1)
	return v
}

// matrix_matrix_mul returns the matrix multiplication (scaled)
//
//  c := alpha⋅a⋅b    ⇒    cij := alpha * aik * bkj
//
// matrix_matrix_mul_f32 performs a row-major single-precision matrix product.
pub fn matrix_matrix_mul_f32(mut c []f32, m int, n int, k int, alpha f32, a []f32, b []f32) {
	blas.sgemm(.no_trans, .no_trans, m, n, k, alpha, a, k, b, n, 0, mut c, n)
}

// matrix_matrix_mul keeps the Strassen path opt-in with -d vsl_strassen_matmul:
// the committed benchmark measures it slower than direct dgemm at every tested
// order. Without the flag the conventional BLAS path always runs; see
// benchmarks/README.md for the numbers.
pub fn matrix_matrix_mul(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	$if vsl_strassen_matmul ? {
		if alpha == 1.0 && c.m == c.n && a.m == a.n && b.m == b.n && a.m == c.m && a.n == b.m && b.n == c.n && c.m >= 128 && matrix_values_finite(a) && matrix_values_finite(b) && matrix_values_in_safe_range(a) && matrix_values_in_safe_range(b) && matrix_dynamic_range_safe(a) && matrix_dynamic_range_safe(b) {
			strassen_matrix_mul(mut c, a, b)
			if matrix_values_finite(c) && strassen_repair_cancellation(mut c, a, b) {
				return
			}
		}
	}
	if c.m < 6 && c.n < 6 && a.n < 30 {
		for i in 0 .. c.m {
			for j := 0; j < c.n; j++ {
				c.set(i, j, 0.0)
				for k := 0; k < a.n; k++ {
					c.add(i, j, alpha * a.get(i, k) * b.get(k, j))
				}
			}
		}
		return
	}
	blas.dgemm(.no_trans, .no_trans, a.m, b.n, a.n, alpha, a.data, a.n, b.data, b.n, 0.0, mut
		c.data, c.n)
}

fn strassen_matrix_mul(mut c Matrix[f64], a &Matrix[f64], b &Matrix[f64]) {
	n := c.m
	strassen_flat(mut c.data, a.data, b.data, n)
}

fn matrix_values_finite(m &Matrix[f64]) bool {
	for value in m.data {
		if value != value || value == math.inf(1) || value == math.inf(-1) {
			return false
		}
	}
	return true
}

fn matrix_values_in_safe_range(m &Matrix[f64]) bool {
	for value in m.data {
		av := if value < 0 { -value } else { value }
		// !(av <= 1e150) also rejects NaN, which `av > 1e150` would miss.
		if !(av <= 1e150) {
			return false
		}
	}
	return true
}

// matrix_dynamic_range_safe rejects inputs whose largest and smallest nonzero
// magnitudes differ enough that Strassen's quadrant additions/subtractions can
// absorb a smaller summand. Such cases keep the conventional BLAS path, which
// does not mix operands across quadrants before multiplying.
fn matrix_dynamic_range_safe(m &Matrix[f64]) bool {
	mut max_abs := 0.0
	mut min_abs := math.inf(1)
	for value in m.data {
		av := if value < 0 { -value } else { value }
		if av == 0.0 {
			continue
		}
		if av > max_abs {
			max_abs = av
		}
		if av < min_abs {
			min_abs = av
		}
	}
	if min_abs == math.inf(1) {
		return true
	}
	return max_abs / min_abs <= 1e15
}

// strassen_error_bound conservatively bounds the per-entry forward error
// of the raw strassen_matrix_mul result.
//
// Derivation (binary64 unit roundoff u = 2^-53, eps = 2u): let alpha be the
// largest |a_ij|, beta the largest |b_ij|, n0 = 64 the leaf size and
// d = log2(n/n0) the depth. Quadrants are submatrices, so their entries are
// at most alpha/beta, and a Strassen sum formed at level k has entries at
// most 2^(k+1)*alpha/beta. A leaf dgemm then accumulates at most
// gamma_n0 * (n^2/n0)*alpha*beta <= 2*u*n^2*alpha*beta of error, since
// gamma_n0 = n0*u/(1-n0*u) <= 2*n0*u. A four-term combine at level k has
// operands of magnitude <= 2*n*2^k*alpha*beta, so its 3*u rounding
// contributes <= 24*u*n*2^k*alpha*beta; summing k = 0..d-1 gives less than
// (24/n0)*u*n^2*alpha*beta. Sum-formation roundings contribute at most
// (2*d/n0)*u*n^2*alpha*beta. The total is below ~2.5*u*n^2*alpha*beta,
// while this function returns 2*n^2*eps*||a||_inf*||b||_inf =
// 4*u*n^2*||a||_inf*||b||_inf; both infinity norms are at least the largest
// entry, so the returned value dominates the error at every depth.
// strassen_error_bound_test.v checks it against direct dgemm at depths 1-3
// and on a cancellation-shaped input; measured error/bound ratios stayed
// below 2e-6.
fn strassen_error_bound(a &Matrix[f64], b &Matrix[f64]) f64 {
	n := a.n
	mut max_row_a := 0.0
	mut max_row_b := 0.0
	for i in 0 .. n {
		mut sum_a := 0.0
		mut sum_b := 0.0
		for j in 0 .. n {
			va := a.data[i * n + j]
			vb := b.data[i * n + j]
			sum_a += if va < 0 { -va } else { va }
			sum_b += if vb < 0 { -vb } else { vb }
		}
		if sum_a > max_row_a {
			max_row_a = sum_a
		}
		if sum_b > max_row_b {
			max_row_b = sum_b
		}
	}
	return 2.0 * f64(n) * f64(n) * 2.220446049250313e-16 * max_row_a * max_row_b
}

// strassen_repair_cancellation recomputes entries of c whose magnitude
// sits below four times the forward-error bound: those are exactly the
// entries where the combine step can cancel far below the scale of the
// subproducts (crafted quadrant-uniform inputs pass every input guard
// yet lose ~24 digits). When more than a quarter of the entries would
// need repair the whole Strassen result is discarded instead and the
// caller re-runs the conventional BLAS path. Returns false when the
// result was discarded.
fn strassen_repair_cancellation(mut c Matrix[f64], a &Matrix[f64], b &Matrix[f64]) bool {
	bound := strassen_error_bound(a, b)
	if bound == 0.0 {
		// A or B is all zeros: every product is exactly zero.
		return true
	}
	n := c.m
	threshold := 4.0 * bound
	mut suspects := 0
	for value in c.data {
		av := if value < 0 { -value } else { value }
		if av <= threshold {
			suspects++
		}
	}
	if suspects * 4 > n * n {
		return false
	}
	for i in 0 .. n {
		for j in 0 .. n {
			index := i * n + j
			value := c.data[index]
			av := if value < 0 { -value } else { value }
			if av <= threshold {
				mut sum := 0.0
				for k in 0 .. n {
					sum += a.data[i * n + k] * b.data[k * n + j]
				}
				c.data[index] = sum
			}
		}
	}
	return true
}

fn strassen_flat(mut c []f64, a []f64, b []f64, n int) {
	if n <= 64 {
		blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a, n, b, n, 0.0, mut c, n)
		return
	}
	if n % 2 != 0 {
		blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a, n, b, n, 0.0, mut c, n)
		return
	}
	half := n / 2
	block := half * half
	mut ws := []f64{len: block * 10}
	mut a11 := unsafe { ws[0..block] }
	mut a12 := unsafe { ws[block..2 * block] }
	mut a21 := unsafe { ws[2 * block..3 * block] }
	mut a22 := unsafe { ws[3 * block..4 * block] }
	mut b11 := unsafe { ws[4 * block..5 * block] }
	mut b12 := unsafe { ws[5 * block..6 * block] }
	mut b21 := unsafe { ws[6 * block..7 * block] }
	mut b22 := unsafe { ws[7 * block..8 * block] }
	mut t1 := unsafe { ws[8 * block..9 * block] }
	mut t2 := unsafe { ws[9 * block..10 * block] }
	for i in 0 .. half {
		for j in 0 .. half {
			a11[i * half + j] = a[i * n + j]
			a12[i * half + j] = a[i * n + j + half]
			a21[i * half + j] = a[(i + half) * n + j]
			a22[i * half + j] = a[(i + half) * n + j + half]
			b11[i * half + j] = b[i * n + j]
			b12[i * half + j] = b[i * n + j + half]
			b21[i * half + j] = b[(i + half) * n + j]
			b22[i * half + j] = b[(i + half) * n + j + half]
		}
	}
	mut out := []f64{len: block * 7}
	mut m1 := unsafe { out[0..block] }
	mut m2 := unsafe { out[block..2 * block] }
	mut m3 := unsafe { out[2 * block..3 * block] }
	mut m4 := unsafe { out[3 * block..4 * block] }
	mut m5 := unsafe { out[4 * block..5 * block] }
	mut m6 := unsafe { out[5 * block..6 * block] }
	mut m7 := unsafe { out[6 * block..7 * block] }
	for i in 0 .. block {
		t1[i] = a11[i] + a22[i]
		t2[i] = b11[i] + b22[i]
	}
	strassen_flat(mut m1, t1, t2, half)
	for i in 0 .. block {
		t1[i] = a21[i] + a22[i]
	}
	strassen_flat(mut m2, t1, b11, half)
	for i in 0 .. block {
		t1[i] = b12[i] - b22[i]
	}
	strassen_flat(mut m3, a11, t1, half)
	for i in 0 .. block {
		t1[i] = b21[i] - b11[i]
	}
	strassen_flat(mut m4, a22, t1, half)
	for i in 0 .. block {
		t1[i] = a11[i] + a12[i]
	}
	strassen_flat(mut m5, t1, b22, half)
	for i in 0 .. block {
		t1[i] = a21[i] - a11[i]
		t2[i] = b11[i] + b12[i]
	}
	strassen_flat(mut m6, t1, t2, half)
	for i in 0 .. block {
		t1[i] = a12[i] - a22[i]
		t2[i] = b21[i] + b22[i]
	}
	strassen_flat(mut m7, t1, t2, half)
	for i in 0 .. half {
		for j in 0 .. half {
			idx := i * half + j
			c11 := m1[idx] + m4[idx] - m5[idx] + m7[idx]
			c12 := m3[idx] + m5[idx]
			c21 := m2[idx] + m4[idx]
			c22 := m1[idx] - m2[idx] + m3[idx] + m6[idx]
			c[i * n + j] = c11
			c[i * n + j + half] = c12
			c[(i + half) * n + j] = c21
			c[(i + half) * n + j + half] = c22
		}
	}
}

// matrix_tr_matrix_mul returns the matrix multiplication (scaled) with transposed(a)
//
//  c := alpha⋅aᵀ⋅b    ⇒    cij := alpha * aki * bkj
//
pub fn matrix_tr_matrix_mul(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	if c.m < 6 && c.n < 6 && a.m < 30 {
		for i in 0 .. c.m {
			for j := 0; j < c.n; j++ {
				c.set(i, j, 0.0)
				for k := 0; k < a.m; k++ {
					c.add(i, j, alpha * a.get(k, i) * b.get(k, j))
				}
			}
		}
		return
	}
	blas.dgemm(.trans, .no_trans, a.n, b.n, a.m, alpha, a.data, a.n, b.data, b.n, 0.0, mut c.data,
		c.n)
}

// matrix_matrix_tr_mul returns the matrix multiplication (scaled) with transposed(b)
//
//  c := alpha⋅a⋅bᵀ    ⇒    cij := alpha * aik * bjk
//
pub fn matrix_matrix_tr_mul(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.no_trans, .trans, a.m, b.m, a.n, alpha, a.data, a.n, b.data, b.n, 0.0, mut c.data,
		c.n)
}

// matrix_tr_matrix_tr_mul returns the matrix multiplication (scaled) with transposed(a) and transposed(b)
//
//  c := alpha⋅aᵀ⋅bᵀ    ⇒    cij := alpha * aki * bjk
//
pub fn matrix_tr_matrix_tr_mul(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.trans, .trans, a.n, b.m, a.m, alpha, a.data, a.n, b.data, b.n, 0.0, mut c.data, c.n)
}

// matrix_matrix_muladd returns the matrix multiplication (scaled)
//
//  c += alpha⋅a⋅b    ⇒    cij += alpha * aik * bkj
//
pub fn matrix_matrix_muladd(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.no_trans, .no_trans, a.m, b.n, a.n, alpha, a.data, a.n, b.data, b.n, 1.0, mut
		c.data, c.n)
}

// matrix_tr_matrix_muladd returns the matrix multiplication (scaled) with transposed(a)
//
//  c += alpha⋅aᵀ⋅b    ⇒    cij += alpha * aki * bkj
//
pub fn matrix_tr_matrix_muladd(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.trans, .no_trans, a.n, b.n, a.m, alpha, a.data, a.n, b.data, b.n, 1.0, mut c.data,
		c.n)
}

// matrix_matrix_tr_muladd returns the matrix multiplication (scaled) with transposed(b)
//
//  c += alpha⋅a⋅bᵀ    ⇒    cij += alpha * aik * bjk
//
pub fn matrix_matrix_tr_muladd(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.no_trans, .trans, a.m, b.m, a.n, alpha, a.data, a.n, b.data, b.n, 1.0, mut c.data,
		c.n)
}

// matrix_tr_matrix_tr_mul_add returns the matrix multiplication (scaled) with transposed(a) and transposed(b)
//
//  c += alpha⋅aᵀ⋅bᵀ    ⇒    cij += alpha * aki * bjk
//
pub fn matrix_tr_matrix_tr_mul_add(mut c Matrix[f64], alpha f64, a &Matrix[f64], b &Matrix[f64]) {
	blas.dgemm(.trans, .trans, a.n, b.m, a.m, alpha, a.data, a.n, b.data, b.n, 1.0, mut c.data, c.n)
}

// matrix_add adds the scaled components of two matrices
//   res := alpha⋅a + beta⋅b   ⇒   result[i][j] := alpha⋅a[i][j] + beta⋅b[i][j]
pub fn matrix_add(mut res Matrix[f64], alpha f64, a &Matrix[f64], beta f64, b &Matrix[f64]) {
	n := a.data.len // treating these matrices as vectors
	cutoff := 150
	if beta == 1 && n > cutoff {
		res.data = b.data.clone()
		blas.daxpy(n, alpha, a.data, 1, mut res.data, 1)
		return
	}
	m := n % 4
	for i in 0 .. m {
		res.data[i] = alpha * a.data[i] + beta * b.data[i]
	}
	for i := m; i < n; i += 4 {
		res.data[i + 0] = alpha * a.data[i + 0] + beta * b.data[i + 0]
		res.data[i + 1] = alpha * a.data[i + 1] + beta * b.data[i + 1]
		res.data[i + 2] = alpha * a.data[i + 2] + beta * b.data[i + 2]
		res.data[i + 3] = alpha * a.data[i + 3] + beta * b.data[i + 3]
	}
	return
}
