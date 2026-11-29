module la

import math
import vsl.blas

// Deterministic f64 generator so the bound-validation cases are reproducible
// across runs and hosts (no dependence on the global rand state).
fn bound_probe_next(state u64) (u64, f64) {
	next_state := state * 6364136223846793005 + 1442695040888963407
	return next_state, f64(next_state >> 11) / f64(1 << 53)
}

fn bound_probe_matrix(n int, seed u64, scale f64) &Matrix[f64] {
	mut state := seed * 2862933555777941757 + 3037000493
	mut sample := 0.0
	mut m := Matrix.new[f64](n, n)
	for i in 0 .. n {
		for j in 0 .. n {
			state, sample = bound_probe_next(state)
			m.set(i, j, (sample * 2.0 - 1.0) * scale)
		}
	}
	return m
}

// strassen_error_bound is used to decide which output entries can be trusted,
// so it must upper-bound the actual forward error of the raw Strassen result
// at every recursion depth. These cases cover one level (n=128), two levels
// (n=256) and three levels (n=512) of the 64-wide base case.
fn test_strassen_error_bound_holds_across_recursion_depths() {
	for n in [128, 256, 512] {
		for scale in [1e-3, 1.0, 1e3] {
			a := bound_probe_matrix(n, 12345, scale)
			b := bound_probe_matrix(n, 67890, scale)

			mut strassen := Matrix.new[f64](n, n)
			strassen_matrix_mul(mut strassen, a, b)
			mut reference := Matrix.new[f64](n, n)
			blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a.data, n, b.data, n, 0.0,
				mut reference.data, n)

			mut max_error := 0.0
			for i in 0 .. n * n {
				diff := math.abs(strassen.data[i] - reference.data[i])
				if diff > max_error {
					max_error = diff
				}
			}
			bound := strassen_error_bound(a, b)
			assert bound >= max_error, 'n=${n} scale=${scale}: error ${max_error} exceeds bound ${bound}'
		}
	}
}

// The crafted cancellation case is the adversarial shape: quadrants pass every
// input guard, yet the combine step cancels subproducts down to a tiny result.
// The bound must still cover the loss so the suspect entries get repaired.
fn test_strassen_error_bound_covers_quadrant_cancellation() {
	n := 128
	half := n / 2
	mut a := Matrix.new[f64](n, n)
	mut b := Matrix.new[f64](n, n)
	for i in 0 .. half {
		for j in 0 .. half {
			a.set(i, j, 1e135)
			a.set(i, j + half, 1e135)
			a.set(i + half, j, 1e135)
			a.set(i + half, j + half, 1e147)
			b.set(i, j, 1e135)
			b.set(i, j + half, 1e135)
			b.set(i + half, j, 2e135)
			b.set(i + half, j + half, 1e147)
		}
	}

	mut strassen := Matrix.new[f64](n, n)
	strassen_matrix_mul(mut strassen, a, b)
	mut reference := Matrix.new[f64](n, n)
	blas.dgemm(.no_trans, .no_trans, n, n, n, 1.0, a.data, n, b.data, n, 0.0,
		mut reference.data, n)

	mut max_error := 0.0
	for i in 0 .. n * n {
		diff := math.abs(strassen.data[i] - reference.data[i])
		if diff > max_error {
			max_error = diff
		}
	}
	bound := strassen_error_bound(a, b)
	assert bound >= max_error, 'cancellation: error ${max_error} exceeds bound ${bound}'
}
