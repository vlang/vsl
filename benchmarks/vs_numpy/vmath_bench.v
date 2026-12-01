module main

import math
import time
import vsl.float.float32
import vsl.float.float64

// Elementwise exp/expm1/log/log1p/tanh/sigmoid over 1M contiguous elements:
// VSL vectorized kernels vs a scalar `math.*` loop. Compare with
// vmath_numpy_baseline.py (single thread). Build with -prod.

const n = 1_048_576
const reps = 30

fn best_ns(f fn ()) f64 {
	for _ in 0 .. 3 {
		f()
	}
	mut best := i64(1) << 60
	for _ in 0 .. reps {
		started := time.sys_mono_now()
		f()
		best = math.min(best, i64(time.sys_mono_now() - started))
	}
	return f64(best)
}

fn report(label string, kernel_ns f64, scalar_ns f64) {
	println('${label:-14} | vsl ${kernel_ns / 1e6:7.3f} ms (${kernel_ns / f64(n):5.2f} ns/elem) | scalar math ${scalar_ns / 1e6:7.3f} ms (${scalar_ns / f64(n):5.2f} ns/elem) | speedup ${scalar_ns / kernel_ns:5.2f}x')
}

fn main() {
	println('vectorized path: f64=${float64.vmath_vectorized()} f32=${float32.vmath_vectorized()}')
	mut xs := []f64{len: n}
	mut pos := []f64{len: n}
	for i in 0 .. n {
		t := f64(i) / f64(n)
		xs[i] = -8.0 + 16.0 * t
		pos[i] = 0.001 + 1000.0 * t
	}
	mut d := []f64{len: n}
	mut sink := 0.0

	report('exp f64', best_ns(fn [xs, mut d] () {
		float64.exp_unitary_to(mut d, xs)
	}), best_ns(fn [xs, mut d] () {
		for i in 0 .. xs.len {
			d[i] = math.exp(xs[i])
		}
	}))
	report('expm1 f64', best_ns(fn [xs, mut d] () {
		float64.expm1_unitary_to(mut d, xs)
	}), best_ns(fn [xs, mut d] () {
		for i in 0 .. xs.len {
			d[i] = math.expm1(xs[i])
		}
	}))
	report('log f64', best_ns(fn [pos, mut d] () {
		float64.log_unitary_to(mut d, pos)
	}), best_ns(fn [pos, mut d] () {
		for i in 0 .. pos.len {
			d[i] = math.log(pos[i])
		}
	}))
	report('log1p f64', best_ns(fn [pos, mut d] () {
		float64.log1p_unitary_to(mut d, pos)
	}), best_ns(fn [pos, mut d] () {
		for i in 0 .. pos.len {
			d[i] = math.log1p(pos[i])
		}
	}))
	report('tanh f64', best_ns(fn [xs, mut d] () {
		float64.tanh_unitary_to(mut d, xs)
	}), best_ns(fn [xs, mut d] () {
		for i in 0 .. xs.len {
			d[i] = math.tanh(xs[i])
		}
	}))
	report('sigmoid f64', best_ns(fn [xs, mut d] () {
		float64.sigmoid_unitary_to(mut d, xs)
	}), best_ns(fn [xs, mut d] () {
		for i in 0 .. xs.len {
			d[i] = 1.0 / (1.0 + math.exp(-xs[i]))
		}
	}))
	sink += d[n / 2]

	mut xf := []f32{len: n}
	mut pf := []f32{len: n}
	for i in 0 .. n {
		xf[i] = f32(xs[i])
		pf[i] = f32(pos[i])
	}
	mut df := []f32{len: n}
	report('exp f32', best_ns(fn [xf, mut df] () {
		float32.exp_unitary_to(mut df, xf)
	}), best_ns(fn [xf, mut df] () {
		for i in 0 .. xf.len {
			df[i] = f32(math.exp(f64(xf[i])))
		}
	}))
	report('expm1 f32', best_ns(fn [xf, mut df] () {
		float32.expm1_unitary_to(mut df, xf)
	}), best_ns(fn [xf, mut df] () {
		for i in 0 .. xf.len {
			df[i] = f32(math.expm1(f64(xf[i])))
		}
	}))
	report('log f32', best_ns(fn [pf, mut df] () {
		float32.log_unitary_to(mut df, pf)
	}), best_ns(fn [pf, mut df] () {
		for i in 0 .. pf.len {
			df[i] = f32(math.log(f64(pf[i])))
		}
	}))
	report('log1p f32', best_ns(fn [pf, mut df] () {
		float32.log1p_unitary_to(mut df, pf)
	}), best_ns(fn [pf, mut df] () {
		for i in 0 .. pf.len {
			df[i] = f32(math.log1p(f64(pf[i])))
		}
	}))
	report('tanh f32', best_ns(fn [xf, mut df] () {
		float32.tanh_unitary_to(mut df, xf)
	}), best_ns(fn [xf, mut df] () {
		for i in 0 .. xf.len {
			df[i] = f32(math.tanh(f64(xf[i])))
		}
	}))
	report('sigmoid f32', best_ns(fn [xf, mut df] () {
		float32.sigmoid_unitary_to(mut df, xf)
	}), best_ns(fn [xf, mut df] () {
		for i in 0 .. xf.len {
			df[i] = f32(1.0 / (1.0 + math.exp(-f64(xf[i]))))
		}
	}))
	sink += f64(df[n / 2])
	if sink == 12345.678 {
		println(sink)
	}
}
