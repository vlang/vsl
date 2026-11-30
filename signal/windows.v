module signal

import math

fn window_length(n int) !int {
	if n <= 0 {
		return error('signal window: length must be positive')
	}
	return n
}

fn finite_beta(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

// boxcar_window returns n ones.
pub fn boxcar_window(n int) ![]f64 {
	length := window_length(n) or {
		return err
	}
	return []f64{len: length, init: 1.0}
}

fn cosine_window(n int, sym bool, a0 f64, a1 f64, a2 f64) ![]f64 {
	length := window_length(n) or {
		return err
	}
	if length == 1 {
		return [1.0]
	}
	mut values := []f64{len: length}
	denominator := if sym { f64(length - 1) } else { f64(length) }
	for i in 0 .. length {
		angle := 2.0 * math.pi * f64(i) / denominator
		values[i] = a0 - a1 * math.cos(angle) + a2 * math.cos(2.0 * angle)
	}
	return values
}

// hann_window returns the raised-cosine Hann window. sym=true matches SciPy's
// symmetric convention (zero at both ends); sym=false is periodic.
pub fn hann_window(n int, sym bool) ![]f64 {
	return cosine_window(n, sym, 0.5, 0.5, 0.0)
}

// hamming_window returns the Hamming window with coefficients 0.54 and 0.46.
pub fn hamming_window(n int, sym bool) ![]f64 {
	return cosine_window(n, sym, 0.54, 0.46, 0.0)
}

// blackman_window returns the Blackman window with coefficients 0.42, 0.5, 0.08.
pub fn blackman_window(n int, sym bool) ![]f64 {
	return cosine_window(n, sym, 0.42, 0.5, 0.08)
}

// bartlett_window returns a triangular window, symmetric or periodic.
pub fn bartlett_window(n int, sym bool) ![]f64 {
	length := window_length(n) or {
		return err
	}
	if length == 1 {
		return [1.0]
	}
	mut values := []f64{len: length}
	denominator := if sym { f64(length - 1) } else { f64(length) }
	for i in 0 .. length {
		values[i] = 1.0 - math.abs(2.0 * f64(i) / denominator - 1.0)
	}
	return values
}

// log_bessel_i0 returns log(I0(x)) without overflowing for large x. The power
// series is used with an explicit convergence test while it is representable;
// beyond that a fixed-order asymptotic expansion in 1/x keeps the log finite
// for any finite x.
fn log_bessel_i0(x f64) f64 {
	if x == 0.0 {
		return 0.0
	}
	if x <= 700.0 {
		mut term := 1.0
		mut total := 1.0
		quarter := x * x / 4.0
		for k := 1; k <= 2000; k++ {
			term *= quarter / f64(k * k)
			total += term
			if term < total * 1e-18 {
				break
			}
		}
		return math.log(total)
	}
	t := 1.0 / x
	poly := 1.0 + t * (1.0 / 8.0 + t * (9.0 / 128.0 + t * (225.0 / 3072.0 +
		t * (11025.0 / 98304.0 + t * (893025.0 / 3932160.0 +
			t * (108056025.0 / 188743680.0))))))
	return x - 0.5 * (math.log(2.0 * math.pi) + math.log(x)) + math.log(poly)
}

// kaiser_window returns the Kaiser window for shape parameter beta. The
// symmetric convention is used; n == 1 returns [1.0], and n >= 2 is symmetric.
pub fn kaiser_window(n int, beta f64) ![]f64 {
	length := window_length(n) or {
		return err
	}
	if !finite_beta(beta) || beta < 0.0 {
		return error('signal.kaiser_window: beta must be finite and non-negative')
	}
	if length == 1 {
		return [1.0]
	}
	mut values := []f64{len: length}
	denominator := f64(length - 1)
	denominator_log := log_bessel_i0(beta)
	for i in 0 .. length {
		position := 2.0 * f64(i) / denominator - 1.0
		argument := beta * math.sqrt(1.0 - position * position)
		values[i] = math.exp(log_bessel_i0(argument) - denominator_log)
	}
	return values
}
