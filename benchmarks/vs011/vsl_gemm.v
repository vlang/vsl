// Reproducible GEMM benchmark (f64). Prints one CSV line per timed rep.
module main

import time
import vsl.la as vsl_la

fn main() {
	sizes := [256, 512, 1024]
	warmup := 3
	reps := 30
	println('impl,size,rep,ns,checksum')
	for n in sizes {
		mut a := vsl_la.Matrix.new[f64](n, n)
		mut b := vsl_la.Matrix.new[f64](n, n)
		for i in 0 .. n {
			for j in 0 .. n {
				a.set(i, j, f64((i + j) % 7) * 0.01)
				b.set(i, j, f64((i * j) % 5) * 0.02)
			}
		}
		for _ in 0 .. warmup {
			_ := a * b
		}
		for rep in 0 .. reps {
			t0 := time.sys_mono_now()
			product := a * b
			ns := time.sys_mono_now() - t0
			mut checksum := 0.0
			for i in 0 .. n {
				for j in 0 .. n {
					checksum += product.get(i, j) * f64(i + j + 1)
				}
			}
			println('vsl,${n},${rep},${ns},${checksum:.6f}')
		}
	}
}
