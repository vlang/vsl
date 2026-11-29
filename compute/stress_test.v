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

fn stress_context() string {
	cpu := new_cpu_backend()
	return 'backend=${cpu.name()}, available=${available_backends()}'
}

fn stress_assert_close(actual []f64, expected []f64, tolerance f64, label string) {
	assert actual.len == expected.len, '${label}: length ${actual.len} != ${expected.len} (${stress_context()})'
	for i in 0 .. actual.len {
		assert math.abs(actual[i] - expected[i]) <= tolerance, '${label}: index ${i}, got ${actual[i]}, expected ${expected[i]}, tol=${tolerance} (${stress_context()})'
	}
}

fn test_stress_gemm_shapes() {
	cpu := new_cpu_backend()
	for shape in [[1, 1, 1], [3, 4, 5], [8, 8, 8], [17, 23, 31]] {
		m, n, k := shape[0], shape[1], shape[2]
		mut fixture := new_stress_fixture(u64(m * 100000 + n * 100 + k))
		a := stress_vector(mut fixture, m * k)
		b := stress_vector(mut fixture, k * n)
		actual := cpu.gemm(a, b, m, n, k) or {
			assert false, '${stress_context()} GEMM ${shape} failed: ${err}'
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
		tolerance := 1e-12 * f64(k)
		stress_assert_close(actual, expected, tolerance, 'GEMM ${shape}, seed=${fixture.seed}')
	}
}

fn test_stress_gemv_shapes() {
	cpu := new_cpu_backend()
	for shape in [[1, 1], [5, 7], [13, 19], [29, 37]] {
		m, n := shape[0], shape[1]
		mut fixture := new_stress_fixture(u64(m * 1000 + n + 7))
		a := stress_vector(mut fixture, m * n)
		x := stress_vector(mut fixture, n)
		actual := cpu.gemv(a, x, m, n) or {
			assert false, '${stress_context()} GEMV ${shape} failed: ${err}'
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
		stress_assert_close(actual, expected, 1e-12 * f64(n), 'GEMV ${shape}, seed=${fixture.seed}')
	}
}

fn test_stress_activations() {
	cpu := new_cpu_backend()
	mut fixture := new_stress_fixture(4242)
	values := stress_vector(mut fixture, 4096)
	relu_result := cpu.relu(values) or {
		assert false, '${stress_context()} relu failed: ${err}'
		return
	}
	tanh_result := cpu.tanh(values) or {
		assert false, '${stress_context()} tanh failed: ${err}'
		return
	}
	sigmoid_result := cpu.sigmoid(values) or {
		assert false, '${stress_context()} sigmoid failed: ${err}'
		return
	}
	for i, value in values {
		assert relu_result[i] == if value > 0.0 { value } else { 0.0 }
		assert math.abs(tanh_result[i] - math.tanh(value)) < 1e-14
		expected_sigmoid := 1.0 / (1.0 + math.exp(-value))
		assert math.abs(sigmoid_result[i] - expected_sigmoid) < 1e-14
	}
}

fn test_stress_reductions() {
	cpu := new_cpu_backend()
	mut fixture := new_stress_fixture(99)
	values := stress_vector(mut fixture, 512)
	probabilities := cpu.softmax(values) or {
		assert false, '${stress_context()} softmax failed: ${err}'
		return
	}
	mut total := 0.0
	for value in probabilities {
		assert value >= 0.0 && value <= 1.0
		total += value
	}
	assert math.abs(total - 1.0) < 1e-12

	normalized := cpu.layernorm(values, []f64{len: 512, init: 1.0}, []f64{len: 512, init: 0.0}) or {
		assert false, '${stress_context()} layernorm failed: ${err}'
		return
	}
	mut mean := 0.0
	for value in normalized {
		mean += value
	}
	mean /= f64(normalized.len)
	assert math.abs(mean) < 1e-12
}

fn test_stress_conv2d_one_by_one_kernel() {
	cpu := new_cpu_backend()
	mut fixture := new_stress_fixture(7)
	input := stress_vector(mut fixture, 4 * 4)
	kernel := stress_vector(mut fixture, 2)
	// One input channel, two output channels, 1x1 kernel: a pure scaling.
	actual := cpu.conv2d(input, kernel, 1, 4, 4, 1, 2, 1, 1, 1, 1) or {
		assert false, '${stress_context()} conv2d failed: ${err}'
		return
	}
	assert actual.len == 2 * 16
	for i, value in input {
		assert math.abs(actual[i] - value * kernel[0]) < 1e-14
		assert math.abs(actual[16 + i] - value * kernel[1]) < 1e-14
	}
}
