module ndimage

import math

fn test_ndarray_indexing_and_validation() {
	array := NDArray.new([2, 3], [f64(1.0), 2.0, 3.0, 4.0, 5.0, 6.0]) or {
		assert false, 'construction failed'
		return
	}
	_ = array
}

fn test_boundary_modes() {
	array := NDArray.new([3], [f64(10.0), 20.0, 30.0]) or {
		assert false, 'construction failed'
		return
	}
	assert array.sample([-1], .nearest) == 10.0
	assert array.sample([-1], .reflect) == 20.0
	assert array.sample([-1], .mirror) == 10.0
	assert array.sample([-1], .wrap) == 30.0
	assert array.sample([-1], .constant) == 0.0
	assert array.sample([3], .nearest) == 30.0
	assert array.sample([3], .reflect) == 20.0
	assert array.sample([3], .mirror) == 30.0
	assert array.sample([3], .wrap) == 10.0
}

fn test_gaussian_preserves_constant_and_sums_to_one() {
	constant := NDArray.new([2, 2], [f64(2.0), 2.0, 2.0, 2.0])!
	smoothed := gaussian_filter(constant, 1.0, .nearest)!
	for value in smoothed.data {
		assert math.abs(value - 2.0) < 1e-12
	}

	mut impulse_data := []f64{len: 9}
	impulse_data[4] = 1.0
	impulse := NDArray.new([9], impulse_data)!
	response := gaussian_filter(impulse, 1.0, .nearest)!
	mut total := 0.0
	for value in response.data {
		total += value
	}
	assert math.abs(total - 1.0) < 1e-12
	for k in 0 .. 4 {
		assert math.abs(response.data[4 - k] - response.data[4 + k]) < 1e-12
	}
	assert response.data[4] > response.data[2]
}

fn test_uniform_filter_averages_window() {
	array := NDArray.new([5], [0.0, 0.0, 3.0, 0.0, 0.0])!
	filtered := uniform_filter(array, 3, .nearest)!
	assert math.abs(filtered.data[2] - 1.0) < 1e-12
	assert math.abs(filtered.data[1] - 1.0) < 1e-12
	assert math.abs(filtered.data[3] - 1.0) < 1e-12
	constant := NDArray.new([2, 2], [4.0, 4.0, 4.0, 4.0])!
	averaged := uniform_filter(constant, 3, .nearest)!
	for value in averaged.data {
		assert math.abs(value - 4.0) < 1e-12
	}
}

fn test_maximum_and_minimum_filters() {
	array := NDArray.new([5], [1.0, 5.0, 2.0, 4.0, 3.0])!
	maximum := maximum_filter(array, 3, .nearest)!
	minimum := minimum_filter(array, 3, .nearest)!
	assert maximum.data == [5.0, 5.0, 5.0, 4.0, 4.0]
	assert minimum.data == [1.0, 1.0, 2.0, 2.0, 3.0]
}

fn test_percentile_filter_matches_median_and_extrema() {
	array := NDArray.new([7], [3.0, 1.0, 4.0, 1.0, 5.0, 9.0, 2.0])!
	median := median_filter(array, 3, .nearest)!
	percentile := percentile_filter(array, 3, 50.0, .nearest)!
	assert median.data == percentile.data
	minimum := percentile_filter(array, 3, 0.0, .nearest)!
	maximum := percentile_filter(array, 3, 100.0, .nearest)!
	assert minimum.data == minimum_filter(array, 3, .nearest)!.data
	assert maximum.data == maximum_filter(array, 3, .nearest)!.data
}

fn test_laplace_filter_of_linear_ramp_is_zero_inside() {
	array := NDArray.new([5], [1.0, 2.0, 3.0, 4.0, 5.0])!
	laplacian := laplace_filter(array, .nearest)!
	for i in 1 .. 4 {
		assert math.abs(laplacian.data[i]) < 1e-12
	}
	impulse := NDArray.new([5], [0.0, 0.0, 1.0, 0.0, 0.0])!
	response := laplace_filter(impulse, .constant)!
	assert response.data[2] == -2.0
	assert response.data[1] == 1.0
	assert response.data[3] == 1.0
}

fn test_ndimage_filters_reject_invalid_windows() {
	array := NDArray.new([3], [1.0, 2.0, 3.0])!
	if _ := uniform_filter(array, 0, .nearest) {
		assert false, 'zero window should be rejected'
	}
	if _ := percentile_filter(array, 3, 101.0, .nearest) {
		assert false, 'out-of-range percentile should be rejected'
	}
}

fn test_median_filter_removes_impulse() {
	mut data := []f64{len: 5}
	data[2] = 9.0
	array := NDArray.new([5], data)!
	filtered := median_filter(array, 3, .nearest)!
	for value in filtered.data {
		assert value == 0.0
	}
}

fn test_sobel_on_linear_ramp() {
	array := NDArray.new([5], [f64(0.0), 1.0, 2.0, 3.0, 4.0])!
	gradient := sobel_filter(array, 0, .nearest)!
	assert math.abs(gradient.data[1] - 1.0) < 1e-12
	assert math.abs(gradient.data[2] - 1.0) < 1e-12
	assert math.abs(gradient.data[3] - 1.0) < 1e-12
	assert math.abs(gradient.data[0] - 0.5) < 1e-12
	assert math.abs(gradient.data[4] - 0.5) < 1e-12
}

fn test_binary_morphology() {
	array := NDArray.new([3], [f64(1.0), 1.0, 1.0])!
	eroded := binary_erosion(array, 3, .constant)!
	assert eroded.data[0] == 0.0
	assert eroded.data[1] == 1.0
	assert eroded.data[2] == 0.0
	dilated := binary_dilation(array, 3, .constant)!
	for value in dilated.data {
		assert value == 1.0
	}
	opened := binary_opening(array, 3, .constant)!
	assert opened.data[1] == 1.0
	closed := binary_closing(array, 3, .constant)!
	assert closed.data[1] == 1.0
}

fn test_connected_components() {
	mut data := []f64{len: 9}
	data[0] = 1.0
	data[1] = 1.0
	data[8] = 1.0
	array := NDArray.new([3, 3], data)!
	labels, count := label(array)!
	assert count == 2
	assert labels.data[0] == labels.data[1]
	assert labels.data[0] != labels.data[8]
	assert labels.data[4] == 0.0
}

fn test_ndimage_rejects_empty_shape() {
	NDArray.new([], []f64{}) or {
		return
	}
	assert false, 'expected an empty shape to be rejected'
}

fn test_ndimage_rejects_non_positive_extent() {
	NDArray.new([3, 0], []f64{}) or {
		return
	}
	assert false, 'expected a non-positive extent to be rejected'
}

fn test_ndimage_rejects_value_count_mismatch() {
	NDArray.new([2], [f64(1.0)]) or {
		return
	}
	assert false, 'expected a value-count mismatch to be rejected'
}

fn test_ndimage_rejects_overflowing_shape() {
	// The product wraps to zero in 32-bit int arithmetic without the guard.
	NDArray.new([1073741824, 2, 2], []f64{}) or {
		return
	}
	assert false, 'expected an overflowing shape to be rejected'
}

fn test_ndimage_rejects_nan_values() {
	NDArray.new([3], [f64(1.0), math.nan(), 3.0]) or {
		return
	}
	assert false, 'expected NaN values to be rejected'
}

fn test_ndimage_rejects_infinite_values() {
	NDArray.new([3], [f64(1.0), math.inf(1), 3.0]) or {
		return
	}
	assert false, 'expected infinite values to be rejected'
}

fn test_ndimage_rejects_zero_sigma() {
	array := NDArray.new([3], [f64(1.0), 2.0, 3.0])!
	gaussian_filter(array, 0.0, .nearest) or {
		return
	}
	assert false, 'expected zero sigma to be rejected'
}

fn test_ndimage_rejects_non_finite_sigma() {
	array := NDArray.new([3], [f64(1.0), 2.0, 3.0])!
	gaussian_filter(array, math.inf(1), .nearest) or {
		return
	}
	assert false, 'expected infinite sigma to be rejected'
}

fn test_ndimage_rejects_even_window() {
	array := NDArray.new([3], [f64(1.0), 2.0, 3.0])!
	median_filter(array, 2, .nearest) or {
		return
	}
	assert false, 'expected an even window to be rejected'
}

fn test_ndimage_rejects_invalid_axis() {
	array := NDArray.new([3], [f64(1.0), 2.0, 3.0])!
	sobel_filter(array, 1, .nearest) or {
		return
	}
	assert false, 'expected an invalid axis to be rejected'
}

fn test_ndarray_value_rejects_short_coordinate_list() {
	array := NDArray.new([2, 3], [f64(1.0), 2.0, 3.0, 4.0, 5.0, 6.0])!
	array.value([1]) or {
		return
	}
	assert false, 'expected a short coordinate list to be rejected'
}

fn test_ndarray_value_rejects_long_coordinate_list() {
	array := NDArray.new([2, 3], [f64(1.0), 2.0, 3.0, 4.0, 5.0, 6.0])!
	array.value([1, 1, 1]) or {
		return
	}
	assert false, 'expected a long coordinate list to be rejected'
}

fn test_median_filter_rejects_non_finite_input() {
	// Direct literals bypass NDArray.new, so each filter validates its input.
	array := NDArray{ data: [f64(1.0), math.nan(), 3.0], shape: [3] }
	median_filter(array, 3, .nearest) or {
		return
	}
	assert false, 'expected a non-finite input to be rejected before sorting'
}

fn test_binary_erosion_rejects_non_finite_input() {
	array := NDArray{ data: [f64(1.0), math.inf(1), 3.0], shape: [3] }
	binary_erosion(array, 3, .nearest) or {
		return
	}
	assert false, 'expected a non-finite input to be rejected before thresholding'
}

fn test_gaussian_filter_rejects_non_finite_input() {
	array := NDArray{ data: [f64(1.0), math.nan(), 3.0], shape: [3] }
	gaussian_filter(array, 1.0, .nearest) or {
		return
	}
	assert false, 'expected a non-finite input to be rejected'
}

fn test_label_rejects_non_finite_input() {
	array := NDArray{ data: [f64(1.0), math.nan(), 3.0], shape: [3] }
	label(array) or {
		return
	}
	assert false, 'expected a non-finite input to be rejected'
}
