module float64

import math

// Vectorized elementwise math on contiguous slices.
//
// On x86-64 CPUs with AVX2 and FMA (detected at runtime) these functions run
// a hand-vectorized C kernel (vmath_avx2.c) with a maximum error of about
// 1-2 ulp over the whole domain. On every other target (including builds with
// TCC) they fall back to a plain loop over the `math` package, which keeps the
// exact scalar results. The results of the vector kernel can therefore differ
// from `math.*` in the last bit or two.
//
// All functions write dst[i] = f(x[i]) for i in 0 .. x.len, accept dst and x
// that are the same slice (in-place) and panic if dst is shorter than x.
// Special values follow the C99 conventions of the scalar `math` functions.

// vmath_vectorized reports whether the *_unitary_to functions run the AVX2
// kernels on this machine (false means the pure-V `math` fallback is used).
pub fn vmath_vectorized() bool {
	return C.vsl_f64v_available() != 0
}

fn check_vmath_len(name string, dst []f64, x []f64) {
	if dst.len < x.len {
		panic('float64.${name}: dst (len ${dst.len}) is shorter than x (len ${x.len})')
	}
}

// exp_unitary_to sets dst[i] = e^x[i] for every element of x.
pub fn exp_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('exp_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_exp_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = math.exp(v)
	}
}

// expm1_unitary_to sets dst[i] = e^x[i] - 1, accurate for small |x[i]|.
pub fn expm1_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('expm1_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_expm1_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = math.expm1(v)
	}
}

// log_unitary_to sets dst[i] = ln(x[i]); negative inputs give NaN and zero
// gives -Inf.
pub fn log_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('log_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_log_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = math.log(v)
	}
}

// log1p_unitary_to sets dst[i] = ln(1 + x[i]), accurate for small |x[i]|.
pub fn log1p_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('log1p_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_log1p_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = math.log1p(v)
	}
}

// tanh_unitary_to sets dst[i] = tanh(x[i]); the result saturates to +-1 for
// large |x[i]|.
pub fn tanh_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('tanh_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_tanh_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = math.tanh(v)
	}
}

// sigmoid_unitary_to sets dst[i] = 1 / (1 + e^-x[i]) without overflow for
// large negative inputs.
pub fn sigmoid_unitary_to(mut dst []f64, x []f64) {
	check_vmath_len('sigmoid_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f64v_sigmoid_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = sigmoid_scalar(v)
	}
}

// sigmoid_scalar is the pure-V reference used by the fallback path.
fn sigmoid_scalar(v f64) f64 {
	if v >= 0.0 {
		return 1.0 / (1.0 + math.exp(-v))
	}
	e := math.exp(v)
	return e / (1.0 + e)
}
