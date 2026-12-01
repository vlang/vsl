module float64

import math

// Accuracy, special-value, tail and aliasing tests for the vectorized
// *_unitary_to kernels. Accuracy is measured in ulps against the
// double-double references of elementary.v (about 106 bits), so the bound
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

// uniform returns a value in [lo, hi).
fn (mut r VmathXorshift) uniform(lo f64, hi f64) f64 {
	return lo + (hi - lo) * (f64(r.next() >> 11) / 9007199254740992.0)
}

// log_uniform returns a random-sign value with |v| log-uniform in [lo, hi).
fn (mut r VmathXorshift) log_uniform(lo f64, hi f64, signed bool) f64 {
	v := math.exp(r.uniform(math.log(lo), math.log(hi)))
	if signed && r.next() & 1 == 1 {
		return -v
	}
	return v
}

fn vmath_ulp(v f64) f64 {
	e := int((math.f64_bits(math.abs(v)) >> 52) & 0x7ff)
	if e == 0 {
		return math.ldexp(1.0, -1074)
	}
	return math.ldexp(1.0, e - 1075)
}

// vmath_err_ulps returns |got - (hi + lo)| in ulps of hi.
fn vmath_err_ulps(got f64, hi f64, lo f64) f64 {
	return math.abs((got - hi) - lo) / vmath_ulp(hi)
}

fn vmath_sigmoid_dd(x f64) (f64, f64) {
	e_hi, e_lo := exp_dd(-math.abs(x))
	den_hi, den_lo := dd_add(1.0, 0.0, e_hi, e_lo)
	if x >= 0.0 {
		return dd_div(1.0, 0.0, den_hi, den_lo)
	}
	return dd_div(e_hi, e_lo, den_hi, den_lo)
}

struct VmathCase {
	name string
	f    fn (mut []f64, []f64) = unsafe { nil }
	ref  fn (f64) (f64, f64)   = unsafe { nil }
	// scalar math.* reference used for special values.
	scalar fn (f64) f64 = unsafe { nil }
}

fn vmath_cases() []VmathCase {
	return [
		VmathCase{'exp', exp_unitary_to, exp_dd, math.exp},
		VmathCase{'expm1', expm1_unitary_to, expm1_dd, math.expm1},
		VmathCase{'log', log_unitary_to, log_dd, math.log},
		VmathCase{'log1p', log1p_unitary_to, log1p_dd, math.log1p},
		VmathCase{'tanh', tanh_unitary_to, tanh_dd, math.tanh},
		VmathCase{'sigmoid', sigmoid_unitary_to, vmath_sigmoid_dd, sigmoid_scalar},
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

// vmath_sweep evaluates c on xs and returns the maximum error in ulps and
// the argument where it occurs.
fn vmath_sweep(c VmathCase, xs []f64) (f64, f64) {
	mut out := []f64{len: xs.len}
	c.f(mut out, xs)
	mut worst := 0.0
	mut at := 0.0
	for i, x in xs {
		hi, lo := c.ref(x)
		if math.is_nan(hi) || math.is_inf(hi, 0) || hi == 0.0 {
			continue
		}
		e := vmath_err_ulps(out[i], hi, lo)
		if e > worst {
			worst = e
			at = x
		}
	}
	return worst, at
}

fn vmath_uniform_samples(seed u64, n int, lo f64, hi f64) []f64 {
	mut r := VmathXorshift{seed}
	mut xs := []f64{len: n}
	for i in 0 .. n {
		xs[i] = r.uniform(lo, hi)
	}
	return xs
}

fn vmath_log_samples(seed u64, n int, lo f64, hi f64, signed bool) []f64 {
	mut r := VmathXorshift{seed}
	mut xs := []f64{len: n}
	for i in 0 .. n {
		xs[i] = r.log_uniform(lo, hi, signed)
	}
	return xs
}

fn assert_sweep(name string, label string, xs []f64) {
	c := vmath_case(name)
	worst, at := vmath_sweep(c, xs)
	println('float64.${name}_unitary_to ${label}: max ${worst:.3f} ulp at x=${at:e} (${xs.len} points)')
	assert worst <= vmath_max_ulp(), '${name} ${label}: ${worst} ulp at x=${at}'
}

const sweep_n = 250_000

fn test_exp_accuracy_full_domain() {
	assert_sweep('exp', 'full', vmath_uniform_samples(1, sweep_n, -745.0, 709.7))
}

fn test_exp_accuracy_near_zero() {
	assert_sweep('exp', '[-1,1]', vmath_uniform_samples(2, sweep_n, -1.0, 1.0))
	assert_sweep('exp', 'tiny', vmath_log_samples(3, sweep_n, 1e-300, 1e-2, true))
}

fn test_exp_accuracy_subnormal_results() {
	assert_sweep('exp', 'subnormal results', vmath_uniform_samples(4, sweep_n, -745.1, -708.0))
}

fn test_expm1_accuracy() {
	assert_sweep('expm1', 'full', vmath_uniform_samples(5, sweep_n, -45.0, 709.7))
	assert_sweep('expm1', '[-1,1]', vmath_uniform_samples(6, sweep_n, -1.0, 1.0))
	assert_sweep('expm1', 'tiny', vmath_log_samples(7, sweep_n, 1e-300, 1e-2, true))
}

fn test_log_accuracy() {
	assert_sweep('log', 'log-uniform', vmath_log_samples(8, sweep_n, 1e-310, 1e300, false))
	assert_sweep('log', '[0.5,2]', vmath_uniform_samples(9, sweep_n, 0.5, 2.0))
	assert_sweep('log', '[0.99,1.01]', vmath_uniform_samples(10, sweep_n, 0.99, 1.01))
}

fn test_log_accuracy_subnormal_inputs() {
	assert_sweep('log', 'subnormal inputs', vmath_log_samples(11, sweep_n, 5e-324, 2.2e-308, false))
}

fn test_log1p_accuracy() {
	assert_sweep('log1p', 'full', vmath_uniform_samples(12, sweep_n, -0.999999, 1e6))
	assert_sweep('log1p', '[-0.5,0.5]', vmath_uniform_samples(13, sweep_n, -0.5, 0.5))
	assert_sweep('log1p', 'tiny', vmath_log_samples(14, sweep_n, 1e-300, 1e-2, true))
	assert_sweep('log1p', 'huge', vmath_log_samples(15, sweep_n, 1e6, 1e300, false))
}

fn test_tanh_accuracy() {
	assert_sweep('tanh', '[-25,25]', vmath_uniform_samples(16, sweep_n, -25.0, 25.0))
	assert_sweep('tanh', '[-1,1]', vmath_uniform_samples(17, sweep_n, -1.0, 1.0))
	assert_sweep('tanh', 'tiny', vmath_log_samples(18, sweep_n, 1e-300, 1e-1, true))
}

fn test_sigmoid_accuracy() {
	assert_sweep('sigmoid', '[-700,40]', vmath_uniform_samples(19, sweep_n, -700.0, 40.0))
	assert_sweep('sigmoid', '[-8,8]', vmath_uniform_samples(20, sweep_n, -8.0, 8.0))
	assert_sweep('sigmoid', 'tiny', vmath_log_samples(21, sweep_n, 1e-300, 1e-1, true))
}

// Random bit patterns cover every binade, including NaN and Inf payloads.
fn vmath_check_random_bits(name string) {
	c := vmath_case(name)
	mut r := VmathXorshift{0x9e3779b97f4a7c15}
	mut xs := []f64{len: sweep_n}
	for i in 0 .. xs.len {
		xs[i] = math.f64_from_bits(r.next())
	}
	mut out := []f64{len: xs.len}
	c.f(mut out, xs)
	mut worst := 0.0
	mut at := 0.0
	for i, x in xs {
		want := c.scalar(x)
		if math.is_nan(want) || math.is_inf(want, 0) || want == 0.0 {
			// Class must match exactly (NaN, +-Inf, signed zero).
			if math.is_nan(want) {
				assert math.is_nan(out[i]), '${name}(${x}) = ${out[i]}, want NaN'
			} else {
				assert math.f64_bits(out[i]) == math.f64_bits(want), '${name}(${x}) = ${out[i]}, want ${want}'
			}
			continue
		}
		hi, lo := c.ref(x)
		e := vmath_err_ulps(out[i], hi, lo)
		if e > worst {
			worst = e
			at = x
		}
	}
	assert worst <= vmath_max_ulp(), '${name} random bits: ${worst} ulp at x=${at}'
}

fn test_exp_random_bit_patterns() {
	vmath_check_random_bits('exp')
}

fn test_expm1_random_bit_patterns() {
	vmath_check_random_bits('expm1')
}

fn test_log_random_bit_patterns() {
	vmath_check_random_bits('log')
}

fn test_log1p_random_bit_patterns() {
	vmath_check_random_bits('log1p')
}

fn test_tanh_random_bit_patterns() {
	vmath_check_random_bits('tanh')
}

fn test_sigmoid_random_bit_patterns() {
	vmath_check_random_bits('sigmoid')
}

fn vmath_same(got f64, want f64) bool {
	if math.is_nan(want) {
		return math.is_nan(got)
	}
	return math.f64_bits(got) == math.f64_bits(want)
}

fn vmath_check_specials(name string, xs []f64, wants []f64) {
	c := vmath_case(name)
	mut out := []f64{len: xs.len}
	c.f(mut out, xs)
	for i, x in xs {
		assert vmath_same(out[i], wants[i]), '${name}(${x}) = ${out[i]}, want ${wants[i]}'
	}
}

fn test_exp_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, 1.0, 710.0, 800.0, 1e300, -746.0, -800.0, -1e300, 1e-320,
		-1e-320, 709.7, -745.0]
	wants := [nan, inf, 0.0, 1.0, 1.0, math.exp(1.0), inf, inf, inf, 0.0, 0.0, 0.0, 1.0, 1.0,
		math.exp(709.7), math.exp(-745.0)]
	vmath_check_specials('exp', xs, wants)
}

fn test_expm1_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, 710.0, 1e300, -50.0, -1e300, 1e-320, -1e-320, 5e-324]
	wants := [nan, inf, -1.0, 0.0, -0.0, inf, inf, -1.0, -1.0, 1e-320, -1e-320, 5e-324]
	vmath_check_specials('expm1', xs, wants)
}

fn test_log_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, -1.0, -1e-320, 1.0, 5e-324, 1.7976931348623157e308]
	wants := [nan, inf, nan, -inf, -inf, nan, nan, 0.0, math.log(5e-324),
		math.log(1.7976931348623157e308)]
	vmath_check_specials('log', xs, wants)
}

fn test_log1p_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, -1.0, -2.0, -1.0000000001, 5e-324, -5e-324]
	wants := [nan, inf, nan, 0.0, -0.0, -inf, nan, nan, 5e-324, -5e-324]
	vmath_check_specials('log1p', xs, wants)
}

fn test_tanh_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, 30.0, -30.0, 1e300, -1e300, 5e-324, -5e-324, 22.0, 19.1]
	wants := [nan, 1.0, -1.0, 0.0, -0.0, 1.0, -1.0, 1.0, -1.0, 5e-324, -5e-324, 1.0, 1.0]
	vmath_check_specials('tanh', xs, wants)
}

fn test_sigmoid_special_values() {
	inf := math.inf(1)
	nan := math.nan()
	xs := [nan, inf, -inf, 0.0, -0.0, 800.0, -800.0, 1e300, -1e300]
	wants := [nan, 1.0, 0.0, 0.5, 0.5, 1.0, 0.0, 1.0, 0.0]
	vmath_check_specials('sigmoid', xs, wants)
}

fn test_exp_overflow_and_underflow_thresholds() {
	// Just inside / outside the f64 exp thresholds (709.782712893384 and
	// about -745.1332191019411).
	mut out := []f64{len: 4}
	exp_unitary_to(mut out, [709.78, 709.79, -745.0, -745.2])
	assert out[0] > 1.7e308 && math.is_finite(out[0])
	assert math.is_inf(out[1], 1)
	assert out[2] > 0.0 && out[2] < 1e-323
	assert out[3] == 0.0
}

fn test_log_boundary_values() {
	mut out := []f64{len: 5}
	log_unitary_to(mut out, [2.2250738585072014e-308, 2.225073858507201e-308, 1.0, 2.718281828459045,
		1.7976931348623157e308])
	assert math.abs(out[0] - -708.3964185322641) < 1e-12
	assert math.abs(out[1] - -708.3964185322641) < 1e-12
	assert out[2] == 0.0
	assert math.abs(out[3] - 1.0) < 4e-16
	assert math.abs(out[4] - 709.782712893384) < 1e-12
}

fn vmath_fill(n int, seed u64) []f64 {
	return vmath_uniform_samples(seed, n, -3.0, 3.0)
}

// Results must not depend on the slice length or the lane an element lands
// in: every prefix and every suffix view reproduces the full-length result
// bit for bit, and elements past len are never touched.
fn vmath_check_tails(name string) {
	c := vmath_case(name)
	mut xs := vmath_fill(64, 77)
	xs[3] = 0.0
	xs[7] = math.inf(1)
	xs[11] = math.nan()
	mut full := []f64{len: xs.len}
	c.f(mut full, xs)
	for n in 0 .. 18 {
		mut out := []f64{len: 40, init: -12345.0}
		c.f(mut out, xs[..n])
		for i in 0 .. n {
			assert vmath_same(out[i], full[i]), '${name} n=${n} i=${i}: ${out[i]} vs ${full[i]}'
		}
		for i in n .. 40 {
			assert out[i] == -12345.0, '${name} n=${n}: wrote past len at ${i}'
		}
	}
	// Misaligned start offsets.
	for off in 1 .. 9 {
		mut out := []f64{len: 17}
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
	mut want := []f64{len: xs.len}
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
	mut empty := []f64{}
	exp_unitary_to(mut empty, [])
	log_unitary_to(mut empty, [])
	assert empty.len == 0
}

fn test_dst_longer_than_x_is_allowed() {
	mut out := []f64{len: 5, init: 9.0}
	exp_unitary_to(mut out, [0.0, 0.0])
	assert out[0] == 1.0 && out[1] == 1.0
	assert out[2] == 9.0 && out[4] == 9.0
}
