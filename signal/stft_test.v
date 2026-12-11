module signal

import math

fn test_stft_istft_roundtrip_hann_hamming_blackman() {
	n := 512
	mut x := []f64{len: n}
	for i in 0 .. n {
		t := f64(i) / f64(n)
		x[i] = math.sin(2.0 * math.pi * 12.0 * t) + 0.5 * math.cos(2.0 * math.pi * 43.0 * t)
	}

	for win in [StftWindow.hann, .hamming, .blackman] {
		cfg := StftConfig{
			n_fft:      64
			hop_length: 16
			window:     win
			periodic:   true
			center:     true
		}
		spec := stft(x, cfg) or { panic(err) }
		assert spec.n_freqs == 33
		assert spec.n_frames > 0
		rec := istft(spec, cfg, x.len) or { panic(err) }
		assert rec.len == x.len
		for i in 0 .. x.len {
			assert math.abs(rec[i] - x[i]) < 1e-11
		}
	}
}

fn test_stft_tone_peak_and_parseval_spectrogram() {
	n_fft := 64
	bin_target := 8
	n := 256
	mut tone := []f64{len: n}
	for i in 0 .. n {
		tone[i] = math.cos(2.0 * math.pi * f64(bin_target) * f64(i) / f64(n_fft))
	}
	cfg := StftConfig{
		n_fft:      n_fft
		hop_length: 32
		window:     .hann
		periodic:   true
		center:     false
	}
	spec := stft(tone, cfg) or { panic(err) }
	power := spec.power_spectrogram()
	mag := spec.magnitude_spectrogram()
	assert power.len == spec.n_frames * spec.n_freqs
	assert mag.len == power.len

	// Peak bin in every interior frame should match bin_target == 8
	for f in 0 .. spec.n_frames {
		base := f * spec.n_freqs
		mut best_k := 0
		mut best_p := -1.0
		for k in 0 .. spec.n_freqs {
			if power[base + k] > best_p {
				best_p = power[base + k]
				best_k = k
			}
		}
		assert best_k == bin_target
		assert math.abs(mag[base + best_k] * mag[base + best_k] - power[base + best_k]) < 1e-9
	}
}

fn test_stft_odd_n_fft_roundtrip() {
	mut x := []f64{len: 120}
	for i in 0 .. x.len {
		x[i] = math.sin(0.17 * f64(i))
	}
	cfg := StftConfig{
		n_fft:      35
		hop_length: 8
		window:     .hann
		periodic:   true
		center:     true
	}
	spec := stft(x, cfg) or { panic(err) }
	assert spec.n_freqs == 18
	rec := istft(spec, cfg, x.len) or { panic(err) }
	for i in 0 .. x.len {
		assert math.abs(rec[i] - x[i]) < 1e-11
	}
}

fn test_stft_rejects_empty_and_non_finite() {
	if _ := stft([]f64{}, StftConfig{}) {
		assert false, 'expected error for empty signal'
	}
	if _ := stft([1.0, math.nan(), 2.0], StftConfig{ n_fft: 4, hop_length: 2 }) {
		assert false, 'expected error for NaN sample'
	}
	if _ := stft([1.0, 2.0, 3.0, 4.0], StftConfig{ n_fft: 4, hop_length: 0 }) {
		assert false, 'expected error for zero hop_length'
	}
}
