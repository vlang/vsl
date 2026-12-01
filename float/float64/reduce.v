module float64

import math

// Vectorized contiguous reductions: minmax_unitary, min_unitary, max_unitary,
// argmin_unitary, argmax_unitary and sum_unitary.
//
// On x86-64 CPUs with AVX2 (detected at runtime) these run a hand-vectorized C
// kernel (reduce_avx2.c); everywhere else (including TCC builds) a plain V loop
// with the same semantics runs instead.
//
// Semantics, shared by both paths:
//   * NaN: like `np.min`/`np.max`/`np.ptp`, any NaN makes min, max and minmax
//     NaN. argmin/argmax return the index of the FIRST NaN (as `np.argmin`).
//   * Signed zeros: -0 and +0 compare equal, but the returned value is
//     deterministic and order independent (IEEE 754-2019 minimum/maximum):
//     min returns -0 when any -0 is present, max returns +0 when any +0 is
//     present. NumPy does not specify this (its result depends on the SIMD
//     path); `np.argmin`/`np.argmax` treat -0 == +0, as these functions do.
//   * +-Inf order normally.
//   * Ties: argmin/argmax return the lowest index among equal extrema.
//   * Empty input: min, max, minmax, argmin and argmax panic (as NumPy raises
//     ValueError); sum_unitary of an empty slice is 0.
//   * Slices need no particular alignment or length.

// reduce_vectorized reports whether the reductions in this file run the AVX2
// kernels on this machine (false means the pure-V fallback is used).
pub fn reduce_vectorized() bool {
	return C.vsl_f64r_available() != 0
}

fn check_reduce_nonempty(name string, x []f64) {
	if x.len == 0 {
		panic('float64.${name}: empty slice')
	}
}

// minmax_unitary returns (min, max) of x in one pass, so ptp is mx - mn. Any
// NaN in x makes both results NaN. It panics when x is empty.
pub fn minmax_unitary(x []f64) (f64, f64) {
	check_reduce_nonempty('minmax_unitary', x)
	mut out := [f64(0), 0]
	if C.vsl_f64r_minmax_dispatch(i64(x.len), unsafe { &x[0] }, unsafe { &out[0] }) != 0 {
		return out[0], out[1]
	}
	mut mn := x[0]
	mut mx := x[0]
	for v in x {
		if v != v {
			return f64(math.nan()), f64(math.nan())
		}
		if v < mn {
			mn = v
		} else if v == mn && v == 0 && math.signbit(f64(v)) {
			mn = v
		}
		if v > mx {
			mx = v
		} else if v == mx && v == 0 && !math.signbit(f64(v)) {
			mx = v
		}
	}
	return mn, mx
}

// min_unitary returns the smallest element of x (NaN if x contains a NaN).
// It panics when x is empty.
pub fn min_unitary(x []f64) f64 {
	check_reduce_nonempty('min_unitary', x)
	mut out := [f64(0)]
	if C.vsl_f64r_min_dispatch(i64(x.len), unsafe { &x[0] }, unsafe { &out[0] }) != 0 {
		return out[0]
	}
	mn, _ := minmax_unitary(x)
	return mn
}

// max_unitary returns the largest element of x (NaN if x contains a NaN).
// It panics when x is empty.
pub fn max_unitary(x []f64) f64 {
	check_reduce_nonempty('max_unitary', x)
	mut out := [f64(0)]
	if C.vsl_f64r_max_dispatch(i64(x.len), unsafe { &x[0] }, unsafe { &out[0] }) != 0 {
		return out[0]
	}
	_, mx := minmax_unitary(x)
	return mx
}

// argmin_unitary returns the index of the first smallest element of x, or the
// index of the first NaN when x contains one. It panics when x is empty.
pub fn argmin_unitary(x []f64) int {
	check_reduce_nonempty('argmin_unitary', x)
	mut out := [i64(0)]
	if C.vsl_f64r_arg_dispatch(i64(x.len), unsafe { &x[0] }, 0, unsafe { &out[0] }) != 0 {
		return int(out[0])
	}
	mut best := 0
	for i, v in x {
		if v != v {
			return i
		}
		if v < x[best] {
			best = i
		}
	}
	return best
}

// argmax_unitary returns the index of the first largest element of x, or the
// index of the first NaN when x contains one. It panics when x is empty.
pub fn argmax_unitary(x []f64) int {
	check_reduce_nonempty('argmax_unitary', x)
	mut out := [i64(0)]
	if C.vsl_f64r_arg_dispatch(i64(x.len), unsafe { &x[0] }, 1, unsafe { &out[0] }) != 0 {
		return int(out[0])
	}
	mut best := 0
	for i, v in x {
		if v != v {
			return i
		}
		if v > x[best] {
			best = i
		}
	}
	return best
}

// sum_unitary returns the sum of x using pairwise summation, so the rounding
// error grows like O(log n * eps) instead of O(n * eps) for a left-to-right
// loop (the same family of algorithm as NumPy's np.sum). The AVX2 kernel sums
// blocks of up to 1024 elements with 16 independent lanes and adds larger
// inputs by recursive halving; the pure-V fallback follows NumPy's pairwise_sum
// (blocks of 128 with 8 accumulators). Accumulation is in f64. The two paths
// round differently in the last bits; the result for a given path and length is
// deterministic. For a compensated or double-double sum use sum_compensated or
// sum_dd. An empty slice sums to 0.
pub fn sum_unitary(x []f64) f64 {
	if x.len == 0 {
		return 0
	}
	mut out := [f64(0)]
	if C.vsl_f64r_sum_dispatch(i64(x.len), unsafe { &x[0] }, unsafe { &out[0] }) != 0 {
		return out[0]
	}
	return pairwise_sum(x)
}

// pairwise_sum is the pure-V pairwise summation used when no kernel is
// available (algorithm of NumPy's pairwise_sum).
fn pairwise_sum(x []f64) f64 {
	n := x.len
	if n < 8 {
		mut s := f64(0)
		for v in x {
			s += v
		}
		return s
	}
	if n <= 128 {
		mut r := [f64(0), 0, 0, 0, 0, 0, 0, 0]
		for k in 0 .. 8 {
			r[k] = x[k]
		}
		mut i := 8
		for ; i + 8 <= n; i += 8 {
			for k in 0 .. 8 {
				r[k] += x[i + k]
			}
		}
		mut s := ((r[0] + r[1]) + (r[2] + r[3])) + ((r[4] + r[5]) + (r[6] + r[7]))
		for ; i < n; i++ {
			s += x[i]
		}
		return s
	}
	mut n2 := n / 2
	n2 -= n2 % 8
	return pairwise_sum(x[..n2]) + pairwise_sum(x[n2..])
}
