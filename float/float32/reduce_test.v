module float32

import math

// Tests for the vectorized reductions of reduce.v against scalar references.
// They hold for both the AVX2 kernels and the pure-V fallback (TCC, non-x86).

struct ReduceRng {
mut:
	state u64
}

fn (mut r ReduceRng) next() u64 {
	r.state ^= r.state << 13
	r.state ^= r.state >> 7
	r.state ^= r.state << 17
	return r.state
}

fn (mut r ReduceRng) uniform(lo f64, hi f64) f64 {
	return lo + (hi - lo) * (f64(r.next() >> 11) / 9007199254740992.0)
}

fn reduce_random(mut r ReduceRng, n int) []f32 {
	mut x := []f32{len: n}
	for i in 0 .. n {
		x[i] = f32(r.uniform(-100.0, 100.0))
	}
	return x
}

fn reduce_is_nan(v f32) bool {
	return v != v
}

// same_bits compares values including the sign of zero; NaNs match NaNs.
fn same_value(a f32, b f32) bool {
	if reduce_is_nan(a) || reduce_is_nan(b) {
		return reduce_is_nan(a) && reduce_is_nan(b)
	}
	return a == b && math.signbit(f64(a)) == math.signbit(f64(b))
}

// ref_minmax is the scalar reference with the documented semantics.
fn ref_minmax(x []f32) (f32, f32) {
	mut mn := x[0]
	mut mx := x[0]
	mut has_neg_zero := false
	mut has_pos_zero := false
	for v in x {
		if reduce_is_nan(v) {
			return f32(math.nan()), f32(math.nan())
		}
		if v < mn {
			mn = v
		}
		if v > mx {
			mx = v
		}
		if v == 0 {
			if math.signbit(f64(v)) {
				has_neg_zero = true
			} else {
				has_pos_zero = true
			}
		}
	}
	if mn == 0 && has_neg_zero {
		mn = f32(math.copysign(0.0, -1.0))
	}
	if mx == 0 && has_pos_zero {
		mx = f32(0.0)
	}
	return mn, mx
}

fn ref_arg(x []f32, is_max bool) int {
	mut best := 0
	for i, v in x {
		if reduce_is_nan(v) {
			return i
		}
		if (is_max && v > x[best]) || (!is_max && v < x[best]) {
			best = i
		}
	}
	return best
}

fn check_all(label string, x []f32) {
	mn, mx := ref_minmax(x)
	gmn, gmx := minmax_unitary(x)
	assert same_value(gmn, mn), '${label}: minmax min ${gmn} != ${mn}'
	assert same_value(gmx, mx), '${label}: minmax max ${gmx} != ${mx}'
	assert same_value(min_unitary(x), mn), '${label}: min ${min_unitary(x)} != ${mn}'
	assert same_value(max_unitary(x), mx), '${label}: max ${max_unitary(x)} != ${mx}'
	assert argmin_unitary(x) == ref_arg(x, false), '${label}: argmin ${argmin_unitary(x)} != ${ref_arg(x, false)}'
	assert argmax_unitary(x) == ref_arg(x, true), '${label}: argmax ${argmax_unitary(x)} != ${ref_arg(x, true)}'
}

fn test_reduce_random_lengths_and_alignment() {
	mut r := ReduceRng{
		state: 0x9E3779B97F4A7C15
	}
	for n in 1 .. 71 {
		full := reduce_random(mut r, n + 5)
		for off in 0 .. 4 {
			check_all('n=${n} off=${off}', full[off..off + n])
		}
	}
	for n in [100, 127, 128, 129, 1000, 1023, 1024, 1025, 4097, 65537] {
		check_all('n=${n}', reduce_random(mut r, n))
	}
}

fn test_reduce_nan_at_every_position() {
	mut r := ReduceRng{
		state: 12345
	}
	for n in 1 .. 41 {
		base := reduce_random(mut r, n)
		for p in 0 .. n {
			mut x := base.clone()
			x[p] = f32(math.nan())
			check_all('n=${n} nan@${p}', x)
			assert argmin_unitary(x) == p
			assert argmax_unitary(x) == p
			assert reduce_is_nan(min_unitary(x)) && reduce_is_nan(max_unitary(x))
			// A second NaN later must not change the first-NaN index.
			if p + 1 < n {
				x[n - 1] = f32(math.nan())
				assert argmin_unitary(x) == p
			}
		}
	}
}

fn test_reduce_all_nan() {
	for n in [1, 2, 3, 4, 7, 8, 9, 16, 33, 1000] {
		x := []f32{len: n, init: f32(math.nan())}
		mn, mx := minmax_unitary(x)
		assert reduce_is_nan(mn) && reduce_is_nan(mx)
		assert argmin_unitary(x) == 0
		assert argmax_unitary(x) == 0
	}
}

fn test_reduce_infinities() {
	inf := f32(math.inf(1))
	for n in [1, 2, 5, 8, 17, 33, 100] {
		mut r := ReduceRng{
			state: u64(n) * 7919 + 1
		}
		for p in 0 .. n {
			mut x := reduce_random(mut r, n)
			x[p] = inf
			check_all('n=${n} +inf@${p}', x)
			assert max_unitary(x) == inf
			assert argmax_unitary(x) == p
			x[p] = -inf
			check_all('n=${n} -inf@${p}', x)
			assert min_unitary(x) == -inf
			assert argmin_unitary(x) == p
		}
	}
	x := [inf, -inf, 1, 2]
	mn, mx := minmax_unitary(x)
	assert mn == -inf && mx == inf
}

fn test_reduce_ties_first_index() {
	for n in 1 .. 50 {
		for p in 0 .. n {
			// Extremum repeated at p and every later position.
			mut x := []f32{len: n, init: f32(1)}
			for q in p .. n {
				x[q] = f32(7)
			}
			assert argmax_unitary(x) == p, 'argmax n=${n} p=${p}'
			mut y := []f32{len: n, init: f32(1)}
			for q in p .. n {
				y[q] = f32(-7)
			}
			assert argmin_unitary(y) == p, 'argmin n=${n} p=${p}'
		}
		z := []f32{len: n, init: f32(3)}
		assert argmin_unitary(z) == 0 && argmax_unitary(z) == 0
	}
}

fn test_reduce_signed_zeros() {
	pz := f32(0.0)
	nz := f32(math.copysign(0.0, -1.0))
	for n in 1 .. 41 {
		for p in 0 .. n {
			// All +0 with a single -0 at p.
			mut x := []f32{len: n, init: pz}
			x[p] = nz
			check_all('n=${n} -0@${p}', x)
			assert same_value(min_unitary(x), nz)
			assert same_value(max_unitary(x), if n == 1 { nz } else { pz })
			// All -0 with a single +0 at p.
			mut y := []f32{len: n, init: nz}
			y[p] = pz
			check_all('n=${n} +0@${p}', y)
			assert same_value(max_unitary(y), pz)
			assert same_value(min_unitary(y), if n == 1 { pz } else { nz })
			// argmin/argmax treat the zeros as equal: first index.
			assert argmin_unitary(x) == 0 && argmax_unitary(x) == 0
		}
		// Zeros mixed with positive and negative numbers.
		mut m := []f32{len: n, init: f32(2)}
		m[n - 1] = nz
		assert same_value(min_unitary(m), nz)
		assert same_value(max_unitary(m), if n == 1 { nz } else { f32(2) })
	}
	// min of {+0, -0, 5} and max of {+0, -0, -5}.
	assert same_value(min_unitary([pz, nz, f32(5)]), nz)
	assert same_value(max_unitary([nz, pz, f32(-5)]), pz)
	assert same_value(min_unitary([nz, pz, f32(5)]), nz)
	assert same_value(max_unitary([pz, nz, f32(-5)]), pz)
	mn, mx := minmax_unitary([f32(0.0), -1, 1, nz])
	assert mn == -1 && mx == 1
}

fn test_reduce_ptp() {
	mut r := ReduceRng{
		state: 424242
	}
	x := reduce_random(mut r, 100003)
	mn, mx := minmax_unitary(x)
	mut rmn := x[0]
	mut rmx := x[0]
	for v in x {
		if v < rmn {
			rmn = v
		}
		if v > rmx {
			rmx = v
		}
	}
	assert mn == rmn && mx == rmx
}

// exact_sum returns the correctly rounded sum of the f64 values (Shewchuk's
// msum / math.fsum partials algorithm).
fn exact_sum(x []f32) f64 {
	mut partials := []f64{}
	for xv in x {
		mut v := f64(xv)
		mut keep := 0
		for p in partials {
			mut a := v
			mut b := p
			if math.abs(a) < math.abs(b) {
				a, b = b, a
			}
			hi := a + b
			lo := b - (hi - a)
			if lo != 0 {
				partials[keep] = lo
				keep++
			}
			v = hi
		}
		partials.trim(keep)
		partials << v
	}
	mut s := 0.0
	for i := partials.len - 1; i >= 0; i-- {
		s += partials[i]
	}
	return s
}

fn sum_eps() f64 {
	return 1.1920928955078125e-07
}

fn test_sum_small_lengths_exactish() {
	mut r := ReduceRng{
		state: 777
	}
	for n in 0 .. 70 {
		full := reduce_random(mut r, n + 4)
		for off in 0 .. 4 {
			x := full[off..off + n]
			mut abs_sum := 0.0
			for v in x {
				abs_sum += math.abs(f64(v))
			}
			got := f64(sum_unitary(x))
			want := exact_sum(x)
			assert math.abs(got - want) <= 4.0 * sum_eps() * abs_sum, 'n=${n} off=${off} got=${got} want=${want}'
		}
	}
}

fn test_sum_empty_and_special() {
	assert sum_unitary([]f32{}) == 0
	assert reduce_is_nan(sum_unitary([f32(1), f32(math.nan()), 2]))
	inf := f32(math.inf(1))
	assert sum_unitary([f32(1), inf, 2]) == inf
	assert reduce_is_nan(sum_unitary([inf, -inf, f32(1)]))
	for n in [5, 33, 1500] {
		mut x := []f32{len: n, init: f32(1)}
		x[n - 1] = f32(math.nan())
		assert reduce_is_nan(sum_unitary(x))
	}
}

fn test_sum_large_accuracy() {
	mut r := ReduceRng{
		state: 2024
	}
	for n in [1000, 4096, 100000, 1000003] {
		x := reduce_random(mut r, n)
		mut abs_sum := 0.0
		for v in x {
			abs_sum += math.abs(f64(v))
		}
		got := f64(sum_unitary(x))
		want := exact_sum(x)
		// Pairwise bound: ~ log2(n) * eps * sum|x|; assert a loose 8 eps sum|x|.
		assert math.abs(got - want) <= 8.0 * sum_eps() * abs_sum, 'n=${n} got=${got} want=${want}'
	}
}

fn test_sum_beats_naive_on_constant_input() {
	// Left-to-right summation of 0.1 drifts by O(n eps); pairwise stays O(log n eps).
	n := 1000000
	x := []f32{len: n, init: f32(0.1)}
	want := exact_sum(x)
	got := f64(sum_unitary(x))
	mut naive := f32(0)
	for v in x {
		naive += v
	}
	err := math.abs(got - want) / want
	naive_err := math.abs(f64(naive) - want) / want
	assert err <= 16.0 * sum_eps(), 'pairwise relative error ${err}'
	assert err < naive_err, 'pairwise ${err} not better than naive ${naive_err}'
}

fn test_sum_cancellation_cases() {
	// 1e8 + 1 - 1e8 style data: pairwise is not exact but must stay within the bound.
	mut x := []f32{len: 4096, init: f32(1)}
	x[0] = f32(1e6)
	x[4095] = f32(-1e6)
	got := f64(sum_unitary(x))
	assert math.abs(got - 4094.0) <= 4.0 * sum_eps() * (4094.0 + 2e6), 'got=${got}'
}

fn test_reduce_vectorized_reports() {
	// Informational: both paths are exercised by the tests above.
	_ = reduce_vectorized()
}
