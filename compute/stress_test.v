module compute

import math

// Deterministic fixtures: a small splitmix64-style generator. Seed, shape and
// tolerance are included in assertion messages so a failure is reproducible.
struct StressFixture {
pub:
	seed u64
mut:
	state u64
}

fn new_stress_fixture(seed u64) StressFixture {
	return StressFixture{seed, seed}
}

fn stress_u64(mut fixture StressFixture) u64 {
	fixture.state += 0x9e3779b97f4a7c15
	mut z := fixture.state
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ^ (z >> 27)) * 0x94d049bb133111eb
	return z ^ (z >> 31)
}

fn stress_vector(mut fixture StressFixture, count int) []f64 {
	mut values := []f64{len: count}
	for i in 0 .. count {
		bits := stress_u64(mut fixture) >> 11
		values[i] = f64(bits) / 9007199254740992.0 * 2.0 - 1.0
	}
	return values
}

struct StressRun {
	backend Backend
	be      ComputeBackend
	ctx     &ComputeContext
}

fn stress_backend_label(backend Backend) string {
	return match backend {
		.cpu { 'cpu' }
		.cuda { 'cuda' }
		.vulkan { 'vulkan' }
		.vcl { 'vcl' }
		.auto { 'auto' }
	}
}

fn stress_available_labels() string {
	mut labels := []string{}
	for backend in available_backends() {
		labels << stress_backend_label(backend)
	}
	return labels.join(',')
}

// stress_backends always includes CPU first, then every backend compiled into
// this build. Backend availability is a compile-time query; hardware readiness
// is checked separately by stress_prepare.
fn stress_backends() []Backend {
	mut result := [Backend.cpu]
	for backend in available_backends() {
		if backend == .cpu || backend == .auto {
			continue
		}
		result << backend
	}
	return result
}

// stress_prepare creates a strict context so an unavailable backend never
// silently falls back to CPU. A compiled-in accelerator without a usable
// device returns an error, which the callers report as an explicit skip.
fn stress_prepare(backend Backend) !StressRun {
	mut ctx := new_context(backend)
	ctx.with_strict(true)
	be := ctx.resolve_backend() or {
		return err
	}
	return StressRun{backend, be, ctx}
}

fn stress_runs() []StressRun {
	mut runs := []StressRun{}
	for backend in stress_backends() {
		run := stress_prepare(backend) or {
			println('SKIP backend=${stress_backend_label(backend)}: no usable device: ${err} (available=${stress_available_labels()})')
			continue
		}
		runs << run
	}
	assert runs.len > 0 && runs[0].backend == .cpu, 'CPU backend must always be verified'
	return runs
}

fn stress_skip(run StressRun, family string, op string) {
	println('SKIP ${family}: backend=${run.be.name()} does not implement ${op}')
}

// Accelerators may sum in a different order than the portable CPU loops; in
// addition, the Vulkan backend executes in f32 (unit roundoff ~6e-8), so keep
// CPU checks tight while calibrating Vulkan assertions to f32 precision.
fn stress_tolerance(run StressRun, base f64) f64 {
	if run.backend == .cpu {
		return base
	}
	if run.backend == .vulkan {
		return math.max(base * 1000.0, 5e-5)
	}
	return base * 1000.0
}

fn stress_assert_close(actual []f64, expected []f64, tolerance f64, label string, run StressRun) {
	assert actual.len == expected.len, '${label}: length ${actual.len} != ${expected.len} (backend=${run.be.name()}, available=${stress_available_labels()})'
	for i in 0 .. actual.len {
		assert math.abs(actual[i] - expected[i]) <= tolerance, '${label}: index ${i}, got ${actual[i]}, expected ${expected[i]}, tol=${tolerance} (backend=${run.be.name()}, available=${stress_available_labels()})'
	}
}

fn test_stress_gemm_shapes() {
	for run in stress_runs() {
		if !run.be.supports('gemm') {
			stress_skip(run, 'GEMM', 'gemm')
			continue
		}
		for shape in [[1, 1, 1], [3, 4, 5], [8, 8, 8], [17, 23, 31]] {
			m, n, k := shape[0], shape[1], shape[2]
			mut fixture := new_stress_fixture(u64(m * 100000 + n * 100 + k))
			a := stress_vector(mut fixture, m * k)
			b := stress_vector(mut fixture, k * n)
			actual := gemm(run.ctx, a, b, m, n, k) or {
				assert false, 'backend=${run.be.name()} GEMM ${shape} failed: ${err}'
				return
			}
			mut expected := []f64{len: m * n}
			for i in 0 .. m {
				for j in 0 .. n {
					mut sum := 0.0
					for t in 0 .. k {
						sum += a[i * k + t] * b[t * n + j]
					}
					expected[i * n + j] = sum
				}
			}
			tolerance := stress_tolerance(run, 1e-12 * f64(k))
			stress_assert_close(actual, expected, tolerance, 'GEMM ${shape}, seed=${fixture.seed}', run)
		}
	}
}

fn test_stress_gemv_shapes() {
	for run in stress_runs() {
		if !run.be.supports('gemv') {
			stress_skip(run, 'GEMV', 'gemv')
			continue
		}
		for shape in [[1, 1], [5, 7], [13, 19], [29, 37]] {
			m, n := shape[0], shape[1]
			mut fixture := new_stress_fixture(u64(m * 1000 + n + 7))
			a := stress_vector(mut fixture, m * n)
			x := stress_vector(mut fixture, n)
			actual := gemv(run.ctx, a, x, m, n) or {
				assert false, 'backend=${run.be.name()} GEMV ${shape} failed: ${err}'
				return
			}
			mut expected := []f64{len: m}
			for i in 0 .. m {
				mut sum := 0.0
				for j in 0 .. n {
					sum += a[i * n + j] * x[j]
				}
				expected[i] = sum
			}
			tolerance := stress_tolerance(run, 1e-12 * f64(n))
			stress_assert_close(actual, expected, tolerance, 'GEMV ${shape}, seed=${fixture.seed}', run)
		}
	}
}

fn test_stress_activations() {
	for run in stress_runs() {
		ops := ['relu', 'sigmoid', 'tanh']
		mut supported := true
		for op in ops {
			if !run.be.supports(op) {
				stress_skip(run, 'activations', op)
				supported = false
			}
		}
		if !supported {
			continue
		}
		mut fixture := new_stress_fixture(4242)
		values := stress_vector(mut fixture, 4096)
		relu_result := relu(run.ctx, values) or {
			assert false, 'backend=${run.be.name()} relu failed: ${err}'
			return
		}
		tanh_result := tanh(run.ctx, values) or {
			assert false, 'backend=${run.be.name()} tanh failed: ${err}'
			return
		}
		sigmoid_result := sigmoid(run.ctx, values) or {
			assert false, 'backend=${run.be.name()} sigmoid failed: ${err}'
			return
		}
		for i, value in values {
			expected_relu := if value > 0.0 { value } else { 0.0 }
			assert math.abs(relu_result[i] - expected_relu) <= stress_tolerance(run, 1e-12), 'relu: index ${i}, got ${relu_result[i]}, expected ${expected_relu} (backend=${run.be.name()})'
			assert math.abs(tanh_result[i] - math.tanh(value)) <= stress_tolerance(run, 1e-14), 'tanh: index ${i} (backend=${run.be.name()})'
			expected_sigmoid := 1.0 / (1.0 + math.exp(-value))
			assert math.abs(sigmoid_result[i] - expected_sigmoid) <= stress_tolerance(run, 1e-14), 'sigmoid: index ${i} (backend=${run.be.name()})'
		}
	}
}

fn test_stress_vector_and_scalar_ops() {
	for run in stress_runs() {
		ops := ['add_vec', 'mul_vec', 'add_scalar', 'mul_scalar']
		mut supported := true
		for op in ops {
			if !run.be.supports(op) {
				stress_skip(run, 'vector/scalar ops', op)
				supported = false
			}
		}
		if !supported {
			continue
		}
		mut fixture := new_stress_fixture(3103)
		a := stress_vector(mut fixture, 1024)
		b := stress_vector(mut fixture, 1024)
		add_vec_result := add_vec(run.ctx, a, b) or {
			assert false, 'backend=${run.be.name()} add_vec failed: ${err}'
			return
		}
		mul_vec_result := mul_vec(run.ctx, a, b) or {
			assert false, 'backend=${run.be.name()} mul_vec failed: ${err}'
			return
		}
		add_scalar_result := add_scalar(run.ctx, a, 1.25) or {
			assert false, 'backend=${run.be.name()} add_scalar failed: ${err}'
			return
		}
		mul_scalar_result := mul_scalar(run.ctx, a, -2.5) or {
			assert false, 'backend=${run.be.name()} mul_scalar failed: ${err}'
			return
		}
		mut expected_add_vec := []f64{len: a.len}
		mut expected_mul_vec := []f64{len: a.len}
		mut expected_add_scalar := []f64{len: a.len}
		mut expected_mul_scalar := []f64{len: a.len}
		for i in 0 .. a.len {
			expected_add_vec[i] = a[i] + b[i]
			expected_mul_vec[i] = a[i] * b[i]
			expected_add_scalar[i] = a[i] + 1.25
			expected_mul_scalar[i] = a[i] * -2.5
		}
		tolerance := stress_tolerance(run, 1e-12)
		stress_assert_close(add_vec_result, expected_add_vec, tolerance, 'add_vec', run)
		stress_assert_close(mul_vec_result, expected_mul_vec, tolerance, 'mul_vec', run)
		stress_assert_close(add_scalar_result, expected_add_scalar, tolerance, 'add_scalar', run)
		stress_assert_close(mul_scalar_result, expected_mul_scalar, tolerance, 'mul_scalar', run)
	}
}

fn test_stress_reductions() {
	for run in stress_runs() {
		mut fixture := new_stress_fixture(99)
		values := stress_vector(mut fixture, 512)
		if run.be.supports('softmax') {
			probabilities := softmax(run.ctx, values) or {
				assert false, 'backend=${run.be.name()} softmax failed: ${err}'
				return
			}
			// Shifted-softmax reference: subtract the maximum before exp so the
			// check is stable and elementwise, not just a bounds/sum sanity check.
			mut max_value := values[0]
			for value in values {
				if value > max_value {
					max_value = value
				}
			}
			mut expected := []f64{len: values.len}
			mut denominator := 0.0
			for i, value in values {
				expected[i] = math.exp(value - max_value)
				denominator += expected[i]
			}
			for i in 0 .. expected.len {
				expected[i] /= denominator
			}
			stress_assert_close(probabilities, expected, stress_tolerance(run, 1e-12), 'softmax shifted reference, seed=${fixture.seed}', run)
			mut total := 0.0
			for value in probabilities {
				assert value >= 0.0 && value <= 1.0
				total += value
			}
			assert math.abs(total - 1.0) < stress_tolerance(run, 1e-12)
		} else {
			stress_skip(run, 'softmax', 'softmax')
		}
		if run.be.supports('layernorm') {
			// Non-trivial affine parameters: an all-zero vector would fail this
			// elementwise reference.
			mut gamma := []f64{len: values.len}
			mut beta := []f64{len: values.len}
			for i in 0 .. values.len {
				gamma[i] = 0.5 + 0.25 * f64(i % 7)
				beta[i] = -1.0 + 0.125 * f64(i % 5)
			}
			normalized := layernorm(run.ctx, values, gamma, beta) or {
				assert false, 'backend=${run.be.name()} layernorm failed: ${err}'
				return
			}
			mut mean := 0.0
			for value in values {
				mean += value
			}
			mean /= f64(values.len)
			mut variance := 0.0
			for value in values {
				d := value - mean
				variance += d * d
			}
			variance /= f64(values.len)
			inv_std := 1.0 / math.sqrt(variance + 1e-5)
			mut expected := []f64{len: values.len}
			for i, value in values {
				expected[i] = (value - mean) * inv_std * gamma[i] + beta[i]
			}
			stress_assert_close(normalized, expected, stress_tolerance(run, 1e-11), 'layernorm gamma/beta reference, seed=${fixture.seed}', run)
		} else {
			stress_skip(run, 'layernorm', 'layernorm')
		}
	}
}

fn test_stress_conv2d_one_by_one_kernel() {
	for run in stress_runs() {
		if !run.be.supports('conv2d') {
			stress_skip(run, 'conv2d', 'conv2d')
			continue
		}
		mut fixture := new_stress_fixture(7)
		input := stress_vector(mut fixture, 4 * 4)
		kernel := stress_vector(mut fixture, 2)
		// One input channel, two output channels, 1x1 kernel: a pure scaling.
		actual := conv2d(run.ctx, input, kernel, 1, 4, 4, 1, 2, 1, 1, 1, 1) or {
			assert false, 'backend=${run.be.name()} conv2d failed: ${err}'
			return
		}
		assert actual.len == 2 * 16
		for i, value in input {
			assert math.abs(actual[i] - value * kernel[0]) <= stress_tolerance(run, 1e-14), 'conv2d channel 0 index ${i} (backend=${run.be.name()})'
			assert math.abs(actual[16 + i] - value * kernel[1]) <= stress_tolerance(run, 1e-14), 'conv2d channel 1 index ${i} (backend=${run.be.name()})'
		}
	}
}
