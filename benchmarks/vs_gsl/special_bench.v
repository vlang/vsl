// Special-function sweeps: VSL side of the GSL / SciPy comparison (vlang-science/vsl#529).
//
// Usage: special_bench [case|all]
//
// Each case evaluates one function at 100000 equally spaced points
// x_i = lo + (hi - lo) * (i + 0.5) / n (the same expression and evaluation order in
// scipy_baseline.py and gsl_special_bench.c) and times the full sweep. Every 1009th value
// is emitted as `check_samples` so the aggregator can verify agreement before reporting
// any ratio; `checksum` is the sum of all values.
module main

import math
import os
import time
import vsl.benchmarks.util as bu
import vsl.fun

const suite = 'special'
const points = 100000
const sample_stride = 1009
const warmups = 2
const repetitions = 9

struct SpecialCase {
	name    string
	lo      f64
	hi      f64
	tol_abs f64
	tol_rel f64
	eval    fn (f64) f64 = unsafe { nil }
}

fn cases() []SpecialCase {
	return [
		SpecialCase{'erf', -4.0, 4.0, 1e-14, 1e-12, fun.erf},
		SpecialCase{'erfc', -4.0, 6.0, 1e-14, 1e-11, fun.erfc},
		SpecialCase{'gamma', 0.5, 20.0, 0.0, 1e-11, fun.gamma},
		SpecialCase{'lgamma', 0.5, 50.0, 1e-11, 1e-11, fun.log_gamma},
		SpecialCase{'digamma', 0.5, 50.0, 1e-11, 1e-11, fun.digamma},
		SpecialCase{'bessel_j0', 0.1, 50.0, 1e-11, 1e-10, fun.bessel_j0},
		SpecialCase{'bessel_j2', 0.1, 50.0, 1e-11, 1e-10, fn (x f64) f64 {
			return fun.bessel_jn(2, x)
		}},
		SpecialCase{'ellipk', 0.0, 0.99, 0.0, 1e-11, fn (m f64) f64 {
			return fun.ellipk(m) or { math.nan() }
		}},
		SpecialCase{'gammainc_a2.5', 0.01, 15.0, 1e-11, 1e-10, fn (x f64) f64 {
			return fun.gammainc(2.5, x) or { math.nan() }
		}},
		SpecialCase{'betainc_a2_b3', 0.001, 0.999, 1e-11, 1e-10, fn (x f64) f64 {
			return fun.betainc(2.0, 3.0, x) or { math.nan() }
		}},
	]
}

fn now_ms() f64 {
	return f64(time.sys_mono_now()) / 1_000_000.0
}

fn sweep(c SpecialCase, mut out []f64) {
	n := f64(points)
	for i in 0 .. points {
		x := c.lo + (c.hi - c.lo) * (f64(i) + 0.5) / n
		out[i] = c.eval(x)
	}
}

fn main() {
	which := if os.args.len > 1 { os.args[1] } else { 'all' }
	mut ran := false
	for c in cases() {
		if which != 'all' && which != c.name {
			continue
		}
		ran = true
		run_case(c)
	}
	if !ran {
		eprintln('unknown case ${which}')
		exit(2)
	}
}

fn run_case(c SpecialCase) {
	case_id := 'special_${c.name}_${points}'
	mut out := []f64{len: points}
	sweep(c, mut out)
	mut checksum := 0.0
	mut samples_check := []f64{}
	for i, v in out {
		if math.is_nan(v) || math.is_inf(v, 0) {
			mut r := bu.new_record(suite, case_id, 'vsl')
			r.set_str('status', 'fail')
			r.set_str('fail_reason', 'non-finite value at point ${i}')
			r.emit()
			return
		}
		checksum += v
		if i % sample_stride == 0 {
			samples_check << v
		}
	}
	for _ in 0 .. warmups {
		sweep(c, mut out)
	}
	mut samples := []f64{cap: repetitions}
	for _ in 0 .. repetitions {
		t0 := now_ms()
		sweep(c, mut out)
		samples << now_ms() - t0
	}
	mut r := bu.new_record(suite, case_id, 'vsl')
	r.set_str('op', c.name)
	r.set_str('dtype', 'f64')
	r.set_str('device', 'cpu')
	r.set_str('backend', 'pure-v')
	r.set_str('shape', '${points} points in [${c.lo}, ${c.hi}]')
	r.set_str('threads', '1')
	r.set_num('warmups', f64(warmups))
	r.set_num('repetitions', f64(repetitions))
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('ns_per_eval', bu.summarize_samples(samples).median * 1e6 / f64(points))
	r.set_num('checksum', checksum)
	r.set_vec('check_samples', samples_check)
	r.set_num('check_tol_abs', c.tol_abs)
	r.set_num('check_tol_rel', c.tol_rel)
	r.set_num('converged', 1.0)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}
