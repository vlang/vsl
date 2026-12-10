module signal

import math

fn test_firwin_lowpass_is_symmetric_and_preserves_dc() {
	taps := firwin_lowpass(31, 0.1)!
	assert taps.len == 31
	for i in 0 .. 31 {
		assert math.abs(taps[i] - taps[30 - i]) < 1e-15
	}
	mut total := 0.0
	for tap in taps {
		total += tap
	}
	assert math.abs(total - 1.0) < 0.01
}

fn test_firwin_lowpass_attenuates_high_frequencies() {
	taps := firwin_lowpass(63, 0.1)!
	// Magnitude response at DC and at the Nyquist frequency (0.5).
	mut dc := 0.0
	mut nyquist := 0.0
	for i, tap in taps {
		dc += tap
		nyquist += tap * math.cos(math.pi * f64(i))
	}
	assert math.abs(dc) > 0.99
	assert math.abs(nyquist) < 1e-3
}

fn test_firwin_highpass_removes_dc() {
	taps := firwin_highpass(31, 0.2)!
	assert taps.len == 31
	mut total := 0.0
	for tap in taps {
		total += tap
	}
	assert math.abs(total) < 1e-12
}

fn test_firwin_rejects_invalid_cutoff() {
	if _ := firwin_lowpass(11, 0.0) {
		assert false, 'zero cutoff should be rejected'
	}
}

fn test_firwin_rejects_invalid_tap_count() {
	if _ := firwin_lowpass(0, 0.1) {
		assert false, 'zero taps should be rejected'
	}
}

fn test_firwin_highpass_rejects_even_tap_count() {
	if _ := firwin_highpass(10, 0.2) {
		assert false, 'even tap count should be rejected for highpass'
	}
}

fn test_filtfilt_preserves_constant_signal() {
	taps := firwin_lowpass(5, 0.2)!
	input := []f64{len: 50, init: 7.0}
	output := filtfilt(taps, [1.0], input)!
	for value in output {
		assert math.abs(value - 7.0) < 1e-9
	}
}

fn test_filtfilt_is_zero_phase_on_impulse() {
	taps := firwin_lowpass(5, 0.2)!
	mut input := []f64{len: 41}
	input[20] = 1.0
	output := filtfilt(taps, [1.0], input)!
	for i in 0 .. output.len {
		assert math.abs(output[i] - output[output.len - 1 - i]) < 1e-12, 'not symmetric at ${i}'
	}
}

fn test_filtfilt_attenuates_stopband_tone() {
	taps := firwin_lowpass(31, 0.1)!
	mut input := []f64{len: 200}
	for i in 0 .. 200 {
		input[i] = math.sin(2.0 * math.pi * 0.4 * f64(i))
	}
	output := filtfilt(taps, [1.0], input)!
	mut input_energy := 0.0
	mut output_energy := 0.0
	for i in 40 .. 160 {
		input_energy += input[i] * input[i]
		output_energy += output[i] * output[i]
	}
	assert output_energy < 1e-4 * input_energy
}

fn test_filtfilt_preserves_passband_tone() {
	taps := firwin_lowpass(31, 0.1)!
	mut input := []f64{len: 200}
	for i in 0 .. 200 {
		input[i] = math.sin(2.0 * math.pi * 0.02 * f64(i))
	}
	output := filtfilt(taps, [1.0], input)!
	for i in 40 .. 160 {
		assert math.abs(output[i] - input[i]) < 0.05, 'passband distortion at ${i}'
	}
}

fn test_filtfilt_rejects_short_input() {
	taps := firwin_lowpass(5, 0.2)!
	if _ := filtfilt(taps, [1.0], [1.0, 2.0, 3.0]) {
		assert false, 'input shorter than the padding should be rejected'
	}
}

fn test_filtfilt_rejects_non_finite_samples() {
	taps := firwin_lowpass(5, 0.2)!
	mut input := []f64{len: 50, init: 1.0}
	input[10] = math.nan()
	if _ := filtfilt(taps, [1.0], input) {
		assert false, 'non-finite samples should be rejected'
	}
}
