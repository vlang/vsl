module main

import math
import vsl.signal

fn clean_sample(i int) f64 {
	return math.sin(f64(i) * 0.2) + 0.3 * math.cos(f64(i) * 0.7)
}

fn rms_error(values []f64) f64 {
	mut total := 0.0
	for i, value in values {
		delta := value - clean_sample(i)
		total += delta * delta
	}
	return math.sqrt(total / f64(values.len))
}

fn main() {
	count := 64
	mut noisy := []f64{len: count}
	mut clean := []f64{len: count}
	for i in 0 .. count {
		clean[i] = clean_sample(i)
		noisy[i] = clean[i] + 0.25 * math.sin(f64(i) * 37.1)
	}
	window := signal.hann_window(count, true)!
	mut tapered := []f64{len: count}
	for i in 0 .. count {
		tapered[i] = noisy[i] * window[i]
	}

	kernel := []f64{len: 5, init: 0.2}
	moving_average := signal.convolve(noisy, kernel, .same) or {
		eprintln('convolution failed: ${err}')
		return
	}
	smoothed := signal.lfilter([f64(0.2)], [f64(1.0), -0.8], noisy) or {
		eprintln('filter failed: ${err}')
		return
	}
	mut low, mut high := signal.haar_forward(noisy) or {
		eprintln('Haar forward failed: ${err}')
		return
	}
	for i in 0 .. high.len {
		if math.abs(high[i]) < 0.15 {
			high[i] = 0.0
		}
	}
	denoised := signal.haar_inverse(low, high) or {
		eprintln('Haar inverse failed: ${err}')
		return
	}

	println('Hann window endpoints: ${window[0]:.3f}, ${window[count / 2]:.3f}')
	println('Tapered first sample: ${tapered[0]:.6f}')
	println('RMS error: noisy=${rms_error(noisy):.6f}, moving_average=${rms_error(moving_average):.6f}, ' +
		'exponential=${rms_error(smoothed):.6f}, haar=${rms_error(denoised):.6f}, clean=${rms_error(clean):.6f}')
}
