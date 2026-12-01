module float32

import math

// Vectorized elementwise math on contiguous slices.
//
// On x86-64 CPUs with AVX2 and FMA (detected at runtime) these functions run
// a hand-vectorized C kernel (vmath_avx2.c) with a maximum error of about
// 1-2 ulp over the whole domain. On every other target (including builds with
// TCC) they fall back to a plain loop over the `math` package (evaluated in
// f64 and rounded to f32), which keeps the exact scalar results. The results
// of the vector kernel can therefore differ from `math.*` in the last bit or
// two.
//
// All functions write dst[i] = f(x[i]) for i in 0 .. x.len, accept dst and x
// that are the same slice (in-place) and panic if dst is shorter than x.
// Special values follow the C99 conventions of the scalar `math` functions.

// vmath_vectorized reports whether the *_unitary_to functions run the AVX2
// kernels on this machine (false means the pure-V `math` fallback is used).
pub fn vmath_vectorized() bool {
	return C.vsl_f32v_available() != 0
}

fn check_vmath_len(name string, dst []f32, x []f32) {
	if dst.len < x.len {
		panic('float32.${name}: dst (len ${dst.len}) is shorter than x (len ${x.len})')
	}
}

// exp_unitary_to sets dst[i] = e^x[i] for every element of x.
pub fn exp_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('exp_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_exp_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = f32(math.exp(f64(v)))
	}
}

// expm1_unitary_to sets dst[i] = e^x[i] - 1, accurate for small |x[i]|.
pub fn expm1_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('expm1_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_expm1_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = f32(math.expm1(f64(v)))
	}
}

// log_unitary_to sets dst[i] = ln(x[i]); negative inputs give NaN and zero
// gives -Inf.
pub fn log_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('log_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_log_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = f32(math.log(f64(v)))
	}
}

// log1p_unitary_to sets dst[i] = ln(1 + x[i]), accurate for small |x[i]|.
pub fn log1p_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('log1p_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_log1p_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = f32(math.log1p(f64(v)))
	}
}

// tanh_unitary_to sets dst[i] = tanh(x[i]); the result saturates to +-1 for
// large |x[i]|.
pub fn tanh_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('tanh_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_tanh_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = f32(math.tanh(f64(v)))
	}
}

// sigmoid_unitary_to sets dst[i] = 1 / (1 + e^-x[i]) without overflow for
// large negative inputs.
pub fn sigmoid_unitary_to(mut dst []f32, x []f32) {
	check_vmath_len('sigmoid_unitary_to', dst, x)
	if x.len == 0 {
		return
	}
	if C.vsl_f32v_sigmoid_dispatch(x.len, unsafe { &dst[0] }, unsafe { &x[0] }) != 0 {
		return
	}
	for i, v in x {
		dst[i] = sigmoid_scalar(v)
	}
}

// sigmoid_scalar is the pure-V reference used by the fallback path.
fn sigmoid_scalar(v f32) f32 {
	d := f64(v)
	if d >= 0.0 {
		return f32(1.0 / (1.0 + math.exp(-d)))
	}
	e := math.exp(d)
	return f32(e / (1.0 + e))
}
