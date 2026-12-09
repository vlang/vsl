module compute

import math
import os
import vsl.vulkan

fn test_gemv_vulkan_matches_cpu_for_1x1_and_rectangular_shapes() ! {
	if os.getenv('VSL_TEST_VULKAN') != '1' {
		return
	}
	dev := vulkan.new_device() or {
		if is_vulkan_unavailable_err(err) {
			eprintln('SKIP: test_gemv_vulkan_matches_cpu_for_1x1_and_rectangular_shapes — no Vulkan ICD/device available: ${err}')
			return
		}
		return err
	}
	defer {
		dev.release() or {}
	}

	for shape in [[1, 1], [3, 5], [17, 19]] {
		m := shape[0]
		n := shape[1]
		a := []f32{len: m * n, init: f32(index % 13 - 6) / 7}
		x := []f32{len: n, init: f32(index % 9 - 4) / 5}
		actual := gemv_vulkan_f32(dev, a, x, m, n)!
		assert actual.len == m
		for i in 0 .. m {
			mut expected := f32(0)
			for j in 0 .. n {
				expected += a[i * n + j] * x[j]
			}
			assert !math.is_nan(f64(actual[i]))
			assert math.abs(actual[i] - expected) < 1e-4
		}
	}
}
