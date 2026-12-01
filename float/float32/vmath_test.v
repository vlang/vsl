module float32

import math

// Accuracy, special-value, tail and aliasing tests for the vectorized
// *_unitary_to kernels. Accuracy is measured in f32 ulps against the f64
// `math` functions (whose own error is ~2^-29 of an f32 ulp), so the bound
// holds for both the AVX2 kernels and the pure-V fallback.

// The AVX2 kernels are held to 2 ulp. The pure-V fallback is plain `math.*`,
// which is only specified to a few ulp (V's own expm1 reaches ~4.4 ulp and
// the naive sigmoid ~2.3), so it only gets a sanity bound.
fn vmath_max_ulp() f64 {
	return if vmath_vectorized() { 2.0 } else { 8.0 }
}

struct VmathXorshift {
mut:
	state u64
}

fn (mut r VmathXorshift) next() u64 {
	r.state ^= r.state << 13
	r.state ^= r.state >> 7
	r.state ^= r.state << 17
	return r.state
}

fn (mut r VmathXorshift) uniform(lo f64, hi f64) f64 {
	return lo + (hi - lo) * (f64(r.next() >> 11) / 9007199254740992.0)
}

fn vmath_ulp32(v f64) f64 {
	e := int((math.f32_bits(f32(math.abs(v))) >> 23) & 0xff)
	if e == 0 {
		return math.ldexp(1.0, -149)
	}
	return math.ldexp(1.0, e - 150)
}

fn vmath_sigmoid64(x f64) f64 {
	if x >= 0.0 {
		return 1.0 / (1.0 + math.exp(-x))
	}
	e := math.exp(x)
	return e / (1.0 + e)
}

struct VmathCase {
	name string
	f    fn (mut []f32, []f32) = unsafe { nil }
	ref  fn (f64) f64          = unsafe { nil }
}

fn vmath_cases() []VmathCase {
	return [
		VmathCase{'exp', exp_unitary_to, math.exp},
		VmathCase{'expm1', expm1_unitary_to, math.expm1},
		VmathCase{'log', log_unitary_to, math.log},
		VmathCase{'log1p', log1p_unitary_to, math.log1p},
		VmathCase{'tanh', tanh_unitary_to, math.tanh},
		VmathCase{'sigmoid', sigmoid_unitary_to, vmath_sigmoid64},
	]
}

fn vmath_case(name string) VmathCase {
	for c in vmath_cases() {
		if c.name == name {
			return c
		}
	}
	panic('unknown case ${name}')
}

// vmath_sweep returns the maximum error in f32 ulps over xs and the
// argument where it occurs. Lanes whose reference is NaN, infinite, zero or
// outside the f32 normal range are compared for class equality instead.
fn vmath_sweep(c VmathCase, xs []f32) (f64, f32) {
	mut out := []f32{len: xs.len}
	c.f(mut out, xs)
	mut worst := 0.0
	mut at := f32(0)
	for i, x in xs {
		want := c.ref(f64(x))
		wf := f32(want)
		if math.is_nan(want) {
			assert math.is_nan(out[i]), '${c.name}(${x}) = ${out[i]}, want NaN'
			continue
		}
		if math.is_inf(want, 0) || wf == 0.0 {
			// Overflow / underflow lanes must agree except within 1 ulp of the
			// threshold, where the correctly rounded result may flip.
			if f64(out[i]) != f64(wf) {
				near := math.abs(want) < 1.0e-44 || math.abs(want) > 3.4e38
				assert near, '${c.name}(${x}) = ${out[i]}, want ${wf}'
			}
			continue
		}
		if math.is_inf(out[i], 0) {
			assert math.abs(want) > 3.4e38, '${c.name}(${x}) = inf, want ${want}'
			continue
		}
		e := math.abs(f64(out[i]) - want) / vmath_ulp32(want)
		if e > worst {
			worst = e
			at = x
		}
	}
	return worst, at
}

fn vmath_uniform(seed u64, n int, lo f64, hi f64) []f32 {
	mut r := VmathXorshift{seed}
	mut xs := []f32{len: n}
	for i in 0 .. n {
		xs[i] = f32(r.uniform(lo, hi))
	}
	return xs
}

fn vmath_log_uniform(seed u64, n int, lo f64, hi f64, signed bool) []f32 {
	mut r := VmathXorshift{seed}
	mut xs := []f32{len: n}
	for i in 0 .. n {
		v := math.exp(r.uniform(math.log(lo), math.log(hi)))
		xs[i] = if signed && r.next() & 1 == 1 { f32(-v) } else { f32(v) }
	}
	return xs
}

fn assert_sweep(name string, label string, xs []f32) {
	worst, at := vmath_sweep(vmath_case(name), xs)
	println('float32.${name}_unitary_to ${label}: max ${worst:.3f} ulp at x=${at:e} (${xs.len} points)')
	assert worst <= vmath_max_ulp(), '${name} ${label}: ${worst} ulp at x=${at}'
}

const sweep_n = 1_000_000

fn test_exp_accuracy() {
	assert_sweep('exp', 'full', vmath_uniform(1, sweep_n, -104.0, 88.7))
	assert_sweep('exp', '[-1,1]', vmath_uniform(2, sweep_n, -1.0, 1.0))
	assert_sweep('exp', 'tiny', vmath_log_uniform(3, sweep_n, 1e-30, 1e-2, true))
	assert_sweep('exp', 'subnormal results', vmath_uniform(4, sweep_n, -104.0, -87.0))
}

fn test_expm1_accuracy() {
	assert_sweep('expm1', 'full', vmath_uniform(5, sweep_n, -20.0, 88.7))
	assert_sweep('expm1', '[-1,1]', vmath_uniform(6, sweep_n, -1.0, 1.0))
	assert_sweep('expm1', 'tiny', vmath_log_uniform(7, sweep_n, 1e-30, 1e-2, true))
}

fn test_log_accuracy() {
	assert_sweep('log', 'log-uniform', vmath_log_uniform(8, sweep_n, 1.5e-45, 3.4e38, false))
	assert_sweep('log', '[0.5,2]', vmath_uniform(9, sweep_n, 0.5, 2.0))
	assert_sweep('log', '[0.99,1.01]', vmath_uniform(10, sweep_n, 0.99, 1.01))
	assert_sweep('log', 'subnormal inputs', vmath_log_uniform(11, sweep_n, 1.5e-45, 1.17e-38, false))
}

fn test_log1p_accuracy() {
	assert_sweep('log1p', 'full', vmath_uniform(12, sweep_n, -0.99999, 1e6))
	assert_sweep('log1p', '[-0.5,0.5]', vmath_uniform(13, sweep_n, -0.5, 0.5))
	assert_sweep('log1p', 'tiny', vmath_log_uniform(14, sweep_n, 1e-30, 1e-2, true))
	assert_sweep('log1p', 'huge', vmath_log_uniform(15, sweep_n, 1e6, 3e38, false))
}

fn test_tanh_accuracy() {
	assert_sweep('tanh', '[-12,12]', vmath_uniform(16, sweep_n, -12.0, 12.0))
	assert_sweep('tanh', '[-1,1]', vmath_uniform(17, sweep_n, -1.0, 1.0))
	assert_sweep('tanh', 'tiny', vmath_log_uniform(18, sweep_n, 1e-30, 1e-1, true))
}

fn test_sigmoid_accuracy() {
	assert_sweep('sigmoid', '[-104,20]', vmath_uniform(19, sweep_n, -104.0, 20.0))
	assert_sweep('sigmoid', '[-8,8]', vmath_uniform(20, sweep_n, -8.0, 8.0))
	assert_sweep('sigmoid', 'tiny', vmath_log_uniform(21, sweep_n, 1e-30, 1e-1, true))
}

// A stride over every f32 bit pattern touches all binades, both signs and
// the NaN/Inf encodings.
fn vmath_bit_stride_samples() []f32 {
	mut xs := []f32{cap: 1 << 20}
	mut bits := u32(0)
	for {
		xs << math.f32_from_bits(bits)
		next := bits + 4099
		if next < bits {
			break
		}
		bits = next
	}
	return xs
}

fn test_exp_bit_pattern_stride() {
	assert_sweep('exp', 'bit stride', vmath_bit_stride_samples())
}

fn test_expm1_bit_pattern_stride() {
	assert_sweep('expm1', 'bit stride', vmath_bit_stride_samples())
}

fn test_log_bit_pattern_stride() {
	assert_sweep('log', 'bit stride', vmath_bit_stride_samples())
}

fn test_log1p_bit_pattern_stride() {
	assert_sweep('log1p', 'bit stride', vmath_bit_stride_samples())
}

fn test_tanh_bit_pattern_stride() {
	assert_sweep('tanh', 'bit stride', vmath_bit_stride_samples())
}

fn test_sigmoid_bit_pattern_stride() {
	assert_sweep('sigmoid', 'bit stride', vmath_bit_stride_samples())
}

fn vmath_same(got f32, want f32) bool {
	if math.is_nan(want) {
		return math.is_nan(got)
	}
	return math.f32_bits(got) == math.f32_bits(want)
}

fn vmath_check_specials(name string, xs []f32, wants []f32) {
	c := vmath_case(name)
	mut out := []f32{len: xs.len}
	c.f(mut out, xs)
	for i, x in xs {
		assert vmath_same(out[i], wants[i]), '${name}(${x}) = ${out[i]}, want ${wants[i]}'
	}
}

fn test_exp_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, 1.0, 89.0, 100.0, 1e30, -105.0, -200.0, -1e30, 1e-40, -1e-40]
	wants := [nan, inf, 0.0, 1.0, 1.0, f32(math.exp(1.0)), inf, inf, inf, 0.0, 0.0, 0.0, 1.0, 1.0]
	vmath_check_specials('exp', xs, wants)
}

fn test_expm1_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, 89.0, 1e30, -30.0, -1e30, 1e-40, -1e-40]
	wants := [nan, inf, -1.0, 0.0, -0.0, inf, inf, -1.0, -1.0, 1e-40, -1e-40]
	vmath_check_specials('expm1', xs, wants)
}

fn test_log_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, -1.0, -1e-40, 1.0]
	wants := [nan, inf, nan, -inf, -inf, nan, nan, 0.0]
	vmath_check_specials('log', xs, wants)
}

fn test_log1p_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, -1.0, -2.0, -1.0000001, 1e-40, -1e-40]
	wants := [nan, inf, nan, 0.0, -0.0, -inf, nan, nan, 1e-40, -1e-40]
	vmath_check_specials('log1p', xs, wants)
}

fn test_tanh_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, 30.0, -30.0, 1e30, -1e30, 1e-40, -1e-40, 9.2, 9.1]
	wants := [nan, 1.0, -1.0, 0.0, -0.0, 1.0, -1.0, 1.0, -1.0, 1e-40, -1e-40, 1.0, 1.0]
	vmath_check_specials('tanh', xs, wants)
}

fn test_sigmoid_special_values() {
	inf := f32(math.inf(1))
	nan := f32(math.nan())
	xs := [nan, inf, -inf, 0.0, -0.0, 800.0, -800.0, 1e30, -1e30]
	wants := [nan, 1.0, 0.0, 0.5, 0.5, 1.0, 0.0, 1.0, 0.0]
	vmath_check_specials('sigmoid', xs, wants)
}

fn test_exp_overflow_and_underflow_thresholds() {
	mut out := []f32{len: 4}
	exp_unitary_to(mut out, [f32(88.7), 88.8, -103.0, -104.5])
	assert out[0] > 3.0e38 && math.is_finite(out[0])
	assert math.is_inf(out[1], 1)
	assert out[2] > 0.0 && out[2] < 1e-44
	assert out[3] == 0.0
}

fn vmath_fill(n int, seed u64) []f32 {
	return vmath_uniform(seed, n, -3.0, 3.0)
}

// Results must not depend on the slice length or the lane an element lands
// in: every prefix and every offset view reproduces the full-length result
// bit for bit, and elements past len are never touched.
fn vmath_check_tails(name string) {
	c := vmath_case(name)
	mut xs := vmath_fill(64, 77)
	xs[3] = 0.0
	xs[7] = f32(math.inf(1))
	xs[11] = f32(math.nan())
	mut full := []f32{len: xs.len}
	c.f(mut full, xs)
	for n in 0 .. 18 {
		mut out := []f32{len: 40, init: -12345.0}
		c.f(mut out, xs[..n])
		for i in 0 .. n {
			assert vmath_same(out[i], full[i]), '${name} n=${n} i=${i}: ${out[i]} vs ${full[i]}'
		}
		for i in n .. 40 {
			assert out[i] == -12345.0, '${name} n=${n}: wrote past len at ${i}'
		}
	}
	for off in 1 .. 9 {
		mut out := []f32{len: 17}
		c.f(mut out, xs[off..off + 17])
		for i in 0 .. 17 {
			assert vmath_same(out[i], full[off + i]), '${name} off=${off} i=${i}'
		}
	}
}

fn test_exp_tails_and_offsets() {
	vmath_check_tails('exp')
}

fn test_expm1_tails_and_offsets() {
	vmath_check_tails('expm1')
}

fn test_log_tails_and_offsets() {
	vmath_check_tails('log')
}

fn test_log1p_tails_and_offsets() {
	vmath_check_tails('log1p')
}

fn test_tanh_tails_and_offsets() {
	vmath_check_tails('tanh')
}

fn test_sigmoid_tails_and_offsets() {
	vmath_check_tails('sigmoid')
}

fn vmath_check_in_place(name string) {
	c := vmath_case(name)
	xs := vmath_fill(33, 91)
	mut want := []f32{len: xs.len}
	c.f(mut want, xs)
	for n in 0 .. 18 {
		mut buf := xs.clone()
		mut view := unsafe { buf[..n] }
		c.f(mut view, view)
		for i in 0 .. n {
			assert vmath_same(buf[i], want[i]), '${name} in-place n=${n} i=${i}'
		}
		for i in n .. buf.len {
			assert buf[i] == xs[i], '${name} in-place n=${n}: modified past len'
		}
	}
}

fn test_exp_in_place() {
	vmath_check_in_place('exp')
}

fn test_expm1_in_place() {
	vmath_check_in_place('expm1')
}

fn test_log_in_place() {
	vmath_check_in_place('log')
}

fn test_log1p_in_place() {
	vmath_check_in_place('log1p')
}

fn test_tanh_in_place() {
	vmath_check_in_place('tanh')
}

fn test_sigmoid_in_place() {
	vmath_check_in_place('sigmoid')
}

fn test_empty_slices_are_noops() {
	mut empty := []f32{}
	exp_unitary_to(mut empty, [])
	log_unitary_to(mut empty, [])
	assert empty.len == 0
}

fn test_dst_longer_than_x_is_allowed() {
	mut out := []f32{len: 5, init: 9.0}
	exp_unitary_to(mut out, [f32(0.0), 0.0])
	assert out[0] == 1.0 && out[1] == 1.0
	assert out[2] == 9.0 && out[4] == 9.0
}
