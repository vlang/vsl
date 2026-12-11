module signal

import math
import vsl.fft

// StftWindow selects the analysis/synthesis taper window applied to each STFT frame.
pub enum StftWindow {
	hann
	hamming
	blackman
	boxcar
}

// StftConfig configures short-time Fourier transform framing, padding, and windowing.
@[params]
pub struct StftConfig {
pub:
	n_fft      int        = 256
	hop_length int        = 128
	win_length int
	window     StftWindow = .hann
	periodic   bool       = true
	center     bool       = true
}

// StftResult stores the one-sided complex STFT spectrogram in row-major `[frame * n_freqs + bin]` layout.
pub struct StftResult {
pub:
	n_fft      int
	hop_length int
	n_freqs    int
	n_frames   int
	input_len  int
	real       []f64
	imag       []f64
}

fn validate_stft_config(cfg StftConfig) !(int, int, int) {
	if cfg.n_fft <= 1 {
		return error('signal.stft: n_fft must be > 1, got ${cfg.n_fft}')
	}
	if cfg.hop_length <= 0 {
		return error('signal.stft: hop_length must be positive, got ${cfg.hop_length}')
	}
	win_len := if cfg.win_length == 0 { cfg.n_fft } else { cfg.win_length }
	if win_len <= 0 || win_len > cfg.n_fft {
		return error('signal.stft: win_length (${win_len}) must lie in [1, n_fft=${cfg.n_fft}]')
	}
	return cfg.n_fft, cfg.hop_length, win_len
}

fn build_stft_window(cfg StftConfig, n_fft int, win_len int) ![]f64 {
	sym := !cfg.periodic
	core_win := match cfg.window {
		.hann { hann_window(win_len, sym)! }
		.hamming { hamming_window(win_len, sym)! }
		.blackman { blackman_window(win_len, sym)! }
		.boxcar { boxcar_window(win_len)! }
	}
	if win_len == n_fft {
		return core_win
	}
	// Center shorter analysis window inside n_fft-length FFT frame.
	mut padded := []f64{len: n_fft, init: 0.0}
	offset := (n_fft - win_len) / 2
	for i in 0 .. win_len {
		padded[offset + i] = core_win[i]
	}
	return padded
}

fn check_finite_signal(data []f64, label string) ! {
	if data.len == 0 {
		return error('${label}: input signal must not be empty')
	}
	for i, v in data {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('${label}: non-finite sample at index ${i}')
		}
	}
}

// stft computes the one-sided Short-Time Fourier Transform of `signal_data` reusing `vsl.fft` PocketFFT plans.
pub fn stft(signal_data []f64, cfg StftConfig) !StftResult {
	check_finite_signal(signal_data, 'signal.stft')!
	n_fft, hop, win_len := validate_stft_config(cfg)!
	win := build_stft_window(cfg, n_fft, win_len)!

	pad := if cfg.center { n_fft / 2 } else { 0 }
	padded_len := signal_data.len + 2 * pad
	if padded_len < n_fft {
		return error('signal.stft: padded signal length (${padded_len}) is smaller than n_fft (${n_fft})')
	}
	mut work_sig := []f64{len: padded_len, init: 0.0}
	for i in 0 .. signal_data.len {
		work_sig[pad + i] = signal_data[i]
	}

	n_frames := (padded_len - n_fft) / hop + 1
	n_freqs := n_fft / 2 + 1

	mut frame_buf := []f64{len: n_fft}
	plan := fft.create_plan(frame_buf) or {
		return error('signal.stft: failed to create PocketFFT real plan for n_fft=${n_fft}')
	}
	defer {
		fft.destroy_plan(plan)
	}

	mut real := []f64{len: n_frames * n_freqs}
	mut imag := []f64{len: n_frames * n_freqs}

	for f in 0 .. n_frames {
		start := f * hop
		for i in 0 .. n_fft {
			frame_buf[i] = work_sig[start + i] * win[i]
		}
		if fft.forward_fft(plan, mut frame_buf) != 0 {
			return error('signal.stft: forward_fft failed at frame ${f}')
		}
		row_base := f * n_freqs
		// PocketFFT rfft packs DC at [0], positive complex bins at [2k-1, 2k], and Nyquist (when even) at [n_fft-1].
		real[row_base] = frame_buf[0]
		imag[row_base] = 0.0
		max_pair := (n_fft - 1) / 2
		for k in 1 .. max_pair + 1 {
			real[row_base + k] = frame_buf[2 * k - 1]
			imag[row_base + k] = frame_buf[2 * k]
		}
		if (n_fft & 1) == 0 {
			real[row_base + n_fft / 2] = frame_buf[n_fft - 1]
			imag[row_base + n_fft / 2] = 0.0
		}
	}

	return StftResult{
		n_fft:      n_fft
		hop_length: hop
		n_freqs:    n_freqs
		n_frames:   n_frames
		input_len:  signal_data.len
		real:       real
		imag:       imag
	}
}

// power_spectrogram returns `|X(frame, bin)|^2` in row-major `[frame * n_freqs + bin]` order.
pub fn (res StftResult) power_spectrogram() []f64 {
	mut out := []f64{len: res.real.len}
	for i in 0 .. res.real.len {
		re := res.real[i]
		im := res.imag[i]
		out[i] = re * re + im * im
	}
	return out
}

// magnitude_spectrogram returns `|X(frame, bin)|` in row-major `[frame * n_freqs + bin]` order.
pub fn (res StftResult) magnitude_spectrogram() []f64 {
	mut out := []f64{len: res.real.len}
	for i in 0 .. res.real.len {
		re := res.real[i]
		im := res.imag[i]
		out[i] = math.hypot(re, im)
	}
	return out
}

// istft reconstructs a time-domain signal from `res` using weighted overlap-add and `vsl.fft` inverse PocketFFT plans.
// Pass `expected_length <= 0` to use `res.input_len` (or full uncropped length when `res.input_len == 0`).
pub fn istft(res StftResult, cfg StftConfig, expected_length int) ![]f64 {
	n_fft, hop, win_len := validate_stft_config(cfg)!
	if res.n_fft != n_fft || res.hop_length != hop {
		return error('signal.istft: config (n_fft=${n_fft}, hop=${hop}) does not match StftResult (n_fft=${res.n_fft}, hop=${res.hop_length})')
	}
	if res.n_frames <= 0 || res.n_freqs != n_fft / 2 + 1 {
		return error('signal.istft: malformed StftResult dimensions (${res.n_frames}x${res.n_freqs})')
	}
	if res.real.len != res.n_frames * res.n_freqs || res.imag.len != res.n_frames * res.n_freqs {
		return error('signal.istft: StftResult real/imag buffer length mismatch')
	}

	win := build_stft_window(cfg, n_fft, win_len)!
	padded_len := n_fft + (res.n_frames - 1) * hop
	mut out_buf := []f64{len: padded_len, init: 0.0}
	mut win_sum := []f64{len: padded_len, init: 0.0}

	mut frame_buf := []f64{len: n_fft}
	plan := fft.create_plan(frame_buf) or {
		return error('signal.istft: failed to create PocketFFT real plan for n_fft=${n_fft}')
	}
	defer {
		fft.destroy_plan(plan)
	}

	inv_n := 1.0 / f64(n_fft)
	max_pair := (n_fft - 1) / 2
	for f in 0 .. res.n_frames {
		row_base := f * res.n_freqs
		frame_buf[0] = res.real[row_base]
		for k in 1 .. max_pair + 1 {
			frame_buf[2 * k - 1] = res.real[row_base + k]
			frame_buf[2 * k] = res.imag[row_base + k]
		}
		if (n_fft & 1) == 0 {
			frame_buf[n_fft - 1] = res.real[row_base + n_fft / 2]
		}
		if fft.backward_fft(plan, mut frame_buf) != 0 {
			return error('signal.istft: backward_fft failed at frame ${f}')
		}
		start := f * hop
		for i in 0 .. n_fft {
			w := win[i]
			out_buf[start + i] += (frame_buf[i] * inv_n) * w
			win_sum[start + i] += w * w
		}
	}

	pad := if cfg.center { n_fft / 2 } else { 0 }
	mut out_len := if expected_length > 0 {
		expected_length
	} else if res.input_len > 0 {
		res.input_len
	} else {
		padded_len - 2 * pad
	}
	if out_len <= 0 || pad + out_len > padded_len {
		return error('signal.istft: invalid output length ${out_len} for padded buffer ${padded_len}')
	}

	mut reconstructed := []f64{len: out_len}
	for i in 0 .. out_len {
		denom := win_sum[pad + i]
		if denom <= 1e-12 {
			return error('signal.istft: NOLA constraint violated (zero window energy at sample ${i}); choose a smaller hop_length or boxcar/hann overlap')
		}
		reconstructed[i] = out_buf[pad + i] / denom
	}
	return reconstructed
}
