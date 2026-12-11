module main

import math
import time
import vsl.compute
import vsl.signal

fn main() {
	report := compute.probe_default_compute_environment()
	println('{"kind":"compute_env","arch":"${report.cpu.arch}","cpus":${report.cpu.logical_cpus},"avx2":${report.cpu.has_avx2},"fma":${report.cpu.has_fma},"default_backend":"${report.active_default}"}')

	sig_len := 16384
	mut x := []f64{len: sig_len}
	for i in 0 .. sig_len {
		t := f64(i) / 16000.0
		x[i] = math.sin(2.0 * math.pi * 440.0 * t) + 0.4 * math.cos(2.0 * math.pi * 1320.0 * t)
	}
	for n_fft in [256, 1024] {
		cfg := signal.StftConfig{
			n_fft:      n_fft
			hop_length: n_fft / 4
			window:     .hann
			periodic:   true
			center:     true
		}
		// Warmup outside timed loop
		spec_w := signal.stft(x, cfg) or { panic(err) }
		_ = signal.istft(spec_w, cfg, x.len) or { panic(err) }

		iters := 20
		sw_fwd := time.new_stopwatch()
		mut checksum := 0.0
		for _ in 0 .. iters {
			sp := signal.stft(x, cfg) or { panic(err) }
			checksum += sp.real[0]
		}
		stft_ms := (f64(sw_fwd.elapsed().nanoseconds()) / 1e6) / f64(iters)

		sw_inv := time.new_stopwatch()
		for _ in 0 .. iters {
			rec := signal.istft(spec_w, cfg, x.len) or { panic(err) }
			checksum += rec[0]
		}
		istft_ms := (f64(sw_inv.elapsed().nanoseconds()) / 1e6) / f64(iters)
		if math.is_nan(checksum) {
			panic('nan checksum')
		}
		println('{"kind":"stft_istft","signal_len":${sig_len},"n_fft":${n_fft},"hop":${n_fft / 4},"frames":${spec_w.n_frames},"iters":${iters},"stft_mean_ms":${stft_ms:.4f},"istft_mean_ms":${istft_ms:.4f}}')
	}
}
