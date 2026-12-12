// Reproducible GEMV benchmark (f64). Prints one CSV line per timed rep.
// Two VSL paths per size, mirroring the GEMM API-vs-kernel finding:
//   vsl-la   : la.matrix_vector_mul (allocates the result, like NumPy A @ x)
//   vsl-blas : blas.dgemv into a preallocated y (allocation excluded)
module main

import time
import vsl.blas
import vsl.la as vsl_la

fn checksum(y []f64) f64 {
	mut s := 0.0
	for i, v in y {
		s += v * f64(i + 1)
	}
	return s
}

fn main() {
	sizes := [256, 512, 1024, 4096]
	warmup := 3
	reps := 30
	println('impl,size,rep,ns,checksum')
	for n in sizes {
		mut a := vsl_la.Matrix.new[f64](n, n)
		for i in 0 .. n {
			for j in 0 .. n {
				a.set(i, j, f64((i + j) % 7) * 0.01)
			}
		}
		mut x := []f64{len: n}
		for j in 0 .. n {
			x[j] = f64(j % 5) * 0.02
		}
		for _ in 0 .. warmup {
			_ := vsl_la.matrix_vector_mul[f64](1.0, a, x)
		}
		for rep in 0 .. reps {
			t0 := time.sys_mono_now()
			y := vsl_la.matrix_vector_mul[f64](1.0, a, x)
			ns := time.sys_mono_now() - t0
			println('vsl-la,${n},${rep},${ns},${checksum(y):.6f}')
		}
		mut y := []f64{len: n}
		for _ in 0 .. warmup {
			blas.dgemv(.no_trans, n, n, 1.0, a.data, n, x, 1, 0.0, mut y, 1)
		}
		for rep in 0 .. reps {
			t0 := time.sys_mono_now()
			blas.dgemv(.no_trans, n, n, 1.0, a.data, n, x, 1, 0.0, mut y, 1)
			ns := time.sys_mono_now() - t0
			println('vsl-blas,${n},${rep},${ns},${checksum(y):.6f}')
		}
	}
}
