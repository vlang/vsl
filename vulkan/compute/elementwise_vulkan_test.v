module compute

import math
import os
import vsl.vulkan

fn is_vulkan_unavailable_err(err IError) bool {
	msg := err.msg()
	return msg.contains('vkCreateInstance failed: -9') || msg.contains('no GPU found')
		|| msg.contains('no physical devices found') || msg.contains('no compute queue family')
}

fn test_elementwise_vulkan_f64_paths_match_cpu() ! {
	if os.getenv('VSL_TEST_VULKAN') != '1' {
		return
	}
	dev := vulkan.new_device() or {
		if is_vulkan_unavailable_err(err) {
			eprintln('SKIP: test_elementwise_vulkan_f64_paths_match_cpu — no Vulkan ICD/device available: ${err}')
			return
		}
		return err
	}
	defer { dev.release() or {} }

	input := [-1000.0, -50.0, -2.0, -0.5, -1e-5, 0.0, 1e-5, 1.5, 50.0, 1000.0]
	tanh := tanh_vulkan(dev, input)!
	for i, value in input {
		assert !math.is_nan(tanh[i])
		assert math.abs(tanh[i] - math.tanh(value)) < 1e-5
	}
	empty_tanh := tanh_vulkan(dev, []f64{})!
	assert empty_tanh.len == 0

	scaled := mul_scalar_vulkan(dev, [1.5, -2.0, 0.25], -3.0)!
	for i, value in [1.5, -2.0, 0.25] {
		assert math.abs(scaled[i] - value * -3.0) < 1e-6
	}

	softmax_input := [1.0, 2.0, 3.0]
	softmax := softmax_vulkan(dev, softmax_input)!
	mut softmax_sum := 0.0
	for value in softmax_input {
		softmax_sum += math.exp(value)
	}
	for i, value in softmax_input {
		expected := math.exp(value) / softmax_sum
		assert math.abs(softmax[i] - expected) < 1e-5
	}

	layernorm_input := [1.0, 2.0, 3.0]
	layernorm := layernorm_vulkan(dev, layernorm_input, [1.0, 1.0, 1.0], [0.0, 0.0, 0.0])!
	mean := (1.0 + 2.0 + 3.0) / 3.0
	variance := ((1.0 - mean) * (1.0 - mean) + (2.0 - mean) * (2.0 - mean) + (3.0 - mean) * (3.0 - mean)) / 3.0
	denominator := math.sqrt(variance + 1e-5)
	for i, value in layernorm_input {
		expected := (value - mean) / denominator
		assert math.abs(layernorm[i] - expected) < 1e-5
	}
}

fn test_binary_vulkan_rejects_mismatched_vector_lengths() ! {
	if os.getenv('VSL_TEST_VULKAN') != '1' {
		return
	}
	dev := vulkan.new_device() or {
		if is_vulkan_unavailable_err(err) {
			eprintln('SKIP: test_binary_vulkan_rejects_mismatched_vector_lengths — no Vulkan ICD/device available: ${err}')
			return
		}
		return err
	}
	defer { dev.release() or {} }

	add_vec_vulkan(dev, [1.0, 2.0], [1.0]) or {
		assert err.msg().contains('vector length mismatch')
		return
	}
	assert false, 'expected mismatched vector lengths to be rejected'
}
