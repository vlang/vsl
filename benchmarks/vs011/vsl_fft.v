// Reproducible real-FFT benchmark (f64). Prints one CSV line per timed rep.
// VSL packed layout (verified empirically against numpy.fft.rfft for x=1..8):
//   p[0] = Re(X0); p[2k-1] = Re(Xk), p[2k] = Im(Xk) for 1 <= k < n/2;
//   p[n-1] = Re(X_{n/2}).
// Checksum = sum(Re_k*(k+1)) + sum(Im_k*(k+1)) over k = 0..n/2, exactly
// matching numpy_fft.py. The per-rep input clone happens outside the timer
// in both implementations (VSL FFT is in-place; NumPy rfft is not, so the
// Python side also clones outside its timer for symmetry of method).
module main

import time
import vsl.fft

fn packed_checksum(p []f64) f64 {
	n := p.len
	mut s := p[0] * 1.0
	for k in 1 .. n / 2 {
		s += (p[2 * k - 1] + p[2 * k]) * f64(k + 1)
	}
	s += p[n - 1] * f64(n / 2 + 1)
	return s
}

fn main() {
	sizes := [1024, 4096, 16384, 65536, 262144, 1048576]
	warmup := 3
	reps := 30
	println('impl,size,rep,ns,checksum')
	for n in sizes {
		mut x := []f64{len: n}
		for i in 0 .. n {
			x[i] = f64((i * 37) % 11) * 0.01 - 0.05
		}
		plan := fft.create_plan(x) or { panic('create_plan returned none') }
		for _ in 0 .. warmup {
			mut buf := x.clone()
			st := fft.forward_fft(plan, mut buf)
			assert st == 0
		}
		for rep in 0 .. reps {
			mut buf := x.clone()
			t0 := time.sys_mono_now()
			st := fft.forward_fft(plan, mut buf)
			ns := time.sys_mono_now() - t0
			assert st == 0
			println('vsl-fft,${n},${rep},${ns},${packed_checksum(buf):.6f}')
		}
		fft.destroy_plan(plan)
	}
}
