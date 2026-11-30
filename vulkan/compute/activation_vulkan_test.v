module compute

import math
import os
import vsl.vulkan

fn test_activation_vulkan_f32_matches_cpu() ! {
	if os.getenv('VSL_TEST_VULKAN') != '1' {
		return
	}
	dev := vulkan.new_device() or { return }
	defer { dev.release() or {} }

	input := [f32(-1000), -20, -3, -1, -1e-4, 0, 1e-4, 1, 3, 20, 1000, f32(math.inf(-1)),
		f32(math.inf(1))]
	softplus := softplus_vulkan_f32(dev, input)!
	selu := selu_vulkan_f32(dev, input)!
	hardswish := hardswish_vulkan_f32(dev, input)!
	tanh_out := tanh_vulkan_f32(dev, input)!

	for i, x in input {
		x64 := f64(x)
		assert !math.is_nan(f64(tanh_out[i]))
		assert math.abs(f64(tanh_out[i]) - math.tanh(x64)) < 1e-5
		if math.is_inf(x64, 1) || math.abs(x64) > 50 {
			continue
		}
		softplus_expected := if x64 > 0 {
			x64 + math.log1p(math.exp(-x64))
		} else {
			math.log1p(math.exp(x64))
		}
		selu_expected := if x64 > 0 {
			1.0507009873554805 * x64
		} else {
			1.0507009873554805 * 1.6732632423543772 * math.expm1(x64)
		}
		hardswish_expected := if x64 <= -3.0 {
			0.0
		} else if x64 >= 3.0 {
			x64
		} else {
			x64 * math.max(0.0, math.min(x64 + 3.0, 6.0)) / 6.0
		}
		assert math.abs(f64(softplus[i]) - softplus_expected) < 1e-5
		assert math.abs(f64(selu[i]) - selu_expected) < 1e-5
		assert math.abs(f64(hardswish[i]) - hardswish_expected) < 1e-5
	}
	nan_out := tanh_vulkan_f32(dev, [f32(math.nan())])!
	assert math.is_nan(f64(nan_out[0]))
}
