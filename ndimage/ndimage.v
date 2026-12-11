module ndimage

import math

// BoundaryMode selects how out-of-range neighbors are sampled.
pub enum BoundaryMode {
	constant
	nearest
	reflect
	mirror
	wrap
}

// NDArray is a row-major N-dimensional f64 array. Only the active array size
// is allocated; shape describes how flat indices map to coordinates.
pub struct NDArray {
pub:
	data  []f64
	shape []int
}

fn finite_data(data []f64) bool {
	for value in data {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return false
		}
	}
	return true
}

fn require_finite(input NDArray, name string) ! {
	if !finite_data(input.data) {
		return error('${name}: input values must be finite')
	}
}

// NDArray.new validates the shape, the value count, and finiteness of values.
pub fn NDArray.new(shape []int, values []f64) !NDArray {
	if shape.len == 0 {
		return error('ndimage: shape must have at least one axis')
	}
	mut count := i64(1)
	for extent in shape {
		if extent <= 0 {
			return error('ndimage: shape extents must be positive')
		}
		if count > i64(max_int) / i64(extent) {
			return error('ndimage: shape extents overflow the array size')
		}
		count *= i64(extent)
	}
	if values.len != int(count) {
		return error('ndimage: value count does not match shape')
	}
	if !finite_data(values) {
		return error('ndimage: values must be finite')
	}
	return NDArray{ data: values.clone(), shape: shape.clone() }
}

fn array_offset(shape []int, coords []int) int {
	mut offset := 0
	mut stride := 1
	for i := shape.len - 1; i >= 0; i-- {
		offset += coords[i] * stride
		stride *= shape[i]
	}
	return offset
}

fn coords_from_index(shape []int, index int) []int {
	mut coords := []int{len: shape.len}
	mut remaining := index
	for i := shape.len - 1; i >= 0; i-- {
		coords[i] = remaining % shape[i]
		remaining /= shape[i]
	}
	return coords
}

fn map_coordinate(index int, extent int, mode BoundaryMode) int {
	if extent == 1 {
		return 0
	}
	if index >= 0 && index < extent {
		return index
	}
	match mode {
		.nearest {
			if index < 0 {
				return 0
			}
			return extent - 1
		}
		.reflect {
			mut value := index
			for value < 0 || value >= extent {
				if value < 0 {
					value = -value
				} else {
					value = 2 * (extent - 1) - value
				}
			}
			return value
		}
		.mirror {
			mut value := index
			for value < 0 || value >= extent {
				if value < 0 {
					value = -value - 1
				} else {
					value = 2 * extent - 1 - value
				}
			}
			return value
		}
		.wrap {
			value := index % extent
			return if value < 0 { value + extent } else { value }
		}
		.constant {
			return -1
		}
	}
	return -1
}

// sample returns the value at coordinates, applying the boundary mode. Under
// .constant, out-of-range coordinates return zero.
pub fn (array &NDArray) sample(coords []int, mode BoundaryMode) f64 {
	if coords.len != array.shape.len {
		return 0.0
	}
	mut mapped := []int{len: coords.len}
	for axis, coordinate in coords {
		value := map_coordinate(coordinate, array.shape[axis], mode)
		if value < 0 {
			return 0.0
		}
		mapped[axis] = value
	}
	return array.data[array_offset(array.shape, mapped)]
}

// value returns the value at in-range coordinates.
pub fn (array &NDArray) value(coords []int) !f64 {
	if coords.len != array.shape.len {
		return error('ndimage: coordinate rank does not match array shape')
	}
	for axis, coordinate in coords {
		if axis >= array.shape.len || coordinate < 0 || coordinate >= array.shape[axis] {
			return error('ndimage: coordinates are outside the array')
		}
	}
	return array.data[array_offset(array.shape, coords)]
}

fn convolve_axis(input NDArray, axis int, weights []f64, mode BoundaryMode) NDArray {
	mut output := []f64{len: input.data.len}
	radius := weights.len / 2
	for index in 0 .. input.data.len {
		coords := coords_from_index(input.shape, index)
		mut probe := coords.clone()
		mut total := 0.0
		for k in -radius .. radius + 1 {
			probe[axis] += k
			total += weights[k + radius] * input.sample(probe, mode)
			probe[axis] -= k
		}
		output[index] = total
	}
	return NDArray{output, input.shape.clone()}
}

// gaussian_filter applies a separable normalized Gaussian. sigma must be
// positive; the per-axis radius is ceil(3 * sigma).
pub fn gaussian_filter(input NDArray, sigma f64, mode BoundaryMode) !NDArray {
	if math.is_nan(sigma) || math.is_inf(sigma, 0) || sigma <= 0.0 {
		return error('ndimage.gaussian_filter: sigma must be positive and finite')
	}
	require_finite(input, 'ndimage.gaussian_filter') or {
		return err
	}
	mut radius := int(math.ceil(3.0 * sigma))
	if radius < 1 {
		radius = 1
	}
	mut weights := []f64{len: 2 * radius + 1}
	mut total_weight := 0.0
	for k in -radius .. radius + 1 {
		value := math.exp(-0.5 * f64(k * k) / (sigma * sigma))
		weights[k + radius] = value
		total_weight += value
	}
	if total_weight == 0.0 || !math.is_finite(total_weight) {
		return error('ndimage.gaussian_filter: kernel normalization is not finite')
	}
	for i in 0 .. weights.len {
		weights[i] /= total_weight
	}
	mut current := input
	for axis in 0 .. input.shape.len {
		current = convolve_axis(current, axis, weights, mode)
	}
	return current
}

fn gather_neighborhood(input NDArray, coords []int, axis int, window int, mode BoundaryMode, mut values []f64) {
	if axis == input.shape.len {
		values << input.sample(coords, mode)
		return
	}
	start := -(window / 2)
	end := window - 1 - window / 2
	mut probe := coords.clone()
	for delta in start .. end + 1 {
		probe[axis] += delta
		gather_neighborhood(input, probe, axis + 1, window, mode, mut values)
		probe[axis] -= delta
	}
}

// median_filter replaces each sample with the median of a hypercube window.
// window must be positive and odd.
pub fn median_filter(input NDArray, window int, mode BoundaryMode) !NDArray {
	if window <= 0 || window % 2 == 0 {
		return error('ndimage.median_filter: window must be positive and odd')
	}
	require_finite(input, 'ndimage.median_filter') or {
		return err
	}
	mut output := []f64{len: input.data.len}
	for index in 0 .. input.data.len {
		coords := coords_from_index(input.shape, index)
		mut values := []f64{}
		gather_neighborhood(input, coords, 0, window, mode, mut values)
		values.sort()
		output[index] = values[values.len / 2]
	}
	return NDArray{output, input.shape.clone()}
}

// uniform_filter replaces each sample with the mean of a hypercube window.
// window must be positive; the box kernel is applied separably per axis.
pub fn uniform_filter(input NDArray, window int, mode BoundaryMode) !NDArray {
	if window <= 0 {
		return error('ndimage.uniform_filter: window must be positive')
	}
	require_finite(input, 'ndimage.uniform_filter') or {
		return err
	}
	weights := []f64{len: window, init: 1.0 / f64(window)}
	mut current := input
	for axis in 0 .. input.shape.len {
		current = convolve_axis(current, axis, weights, mode)
	}
	return current
}

fn extrema_filter(input NDArray, window int, mode BoundaryMode, maximum bool) !NDArray {
	if window <= 0 || window % 2 == 0 {
		return error('ndimage extrema filter: window must be positive and odd')
	}
	require_finite(input, 'ndimage extrema filter') or {
		return err
	}
	mut output := []f64{len: input.data.len}
	for index in 0 .. input.data.len {
		coords := coords_from_index(input.shape, index)
		mut values := []f64{}
		gather_neighborhood(input, coords, 0, window, mode, mut values)
		mut result := values[0]
		for value in values {
			if maximum && value > result {
				result = value
			}
			if !maximum && value < result {
				result = value
			}
		}
		output[index] = result
	}
	return NDArray{output, input.shape.clone()}
}

// maximum_filter replaces each sample with the maximum of a hypercube window.
// window must be positive and odd.
pub fn maximum_filter(input NDArray, window int, mode BoundaryMode) !NDArray {
	return extrema_filter(input, window, mode, true)
}

// minimum_filter replaces each sample with the minimum of a hypercube window.
// window must be positive and odd.
pub fn minimum_filter(input NDArray, window int, mode BoundaryMode) !NDArray {
	return extrema_filter(input, window, mode, false)
}

// percentile_filter replaces each sample with a linearly interpolated
// percentile (0 to 100) of a hypercube window. window must be positive and odd.
pub fn percentile_filter(input NDArray, window int, percentile f64, mode BoundaryMode) !NDArray {
	if window <= 0 || window % 2 == 0 {
		return error('ndimage.percentile_filter: window must be positive and odd')
	}
	if math.is_nan(percentile) || math.is_inf(percentile, 0) || percentile < 0.0
		|| percentile > 100.0 {
		return error('ndimage.percentile_filter: percentile must be between 0 and 100')
	}
	require_finite(input, 'ndimage.percentile_filter') or {
		return err
	}
	mut output := []f64{len: input.data.len}
	for index in 0 .. input.data.len {
		coords := coords_from_index(input.shape, index)
		mut values := []f64{}
		gather_neighborhood(input, coords, 0, window, mode, mut values)
		values.sort()
		position := percentile / 100.0 * f64(values.len - 1)
		lower_index := int(math.floor(position))
		upper_index := int(math.ceil(position))
		fraction := position - f64(lower_index)
		output[index] = values[lower_index] * (1.0 - fraction) + values[upper_index] * fraction
	}
	return NDArray{output, input.shape.clone()}
}

// laplace_filter applies the discrete Laplacian by summing the second
// difference [1, -2, 1] along every axis.
pub fn laplace_filter(input NDArray, mode BoundaryMode) !NDArray {
	require_finite(input, 'ndimage.laplace_filter') or {
		return err
	}
	mut total := []f64{len: input.data.len}
	stencil := [f64(1.0), -2.0, 1.0]
	for axis in 0 .. input.shape.len {
		current := convolve_axis(input, axis, stencil, mode)
		for index in 0 .. total.len {
			total[index] += current.data[index]
		}
	}
	return NDArray{total, input.shape.clone()}
}

// sobel_filter computes the first derivative along axis with a [-1,0,1]/2
// kernel and [1,2,1]/4 smoothing on the remaining axes.
pub fn sobel_filter(input NDArray, axis int, mode BoundaryMode) !NDArray {
	if axis < 0 || axis >= input.shape.len {
		return error('ndimage.sobel_filter: axis is outside the array rank')
	}
	require_finite(input, 'ndimage.sobel_filter') or {
		return err
	}
	for a in 0 .. input.shape.len {
		if input.shape[a] < 3 {
			return error('ndimage.sobel_filter: every axis must have at least three samples')
		}
	}
	mut current := input
	derivative := [f64(-0.5), 0.0, 0.5]
	smoothing := [f64(0.25), 0.5, 0.25]
	for a in 0 .. input.shape.len {
		if a == axis {
			current = convolve_axis(current, a, derivative, mode)
		} else {
			current = convolve_axis(current, a, smoothing, mode)
		}
	}
	return current
}

fn binary_gather(input NDArray, coords []int, axis int, window int, mode BoundaryMode, require_all bool) bool {
	if axis == input.shape.len {
		return input.sample(coords, mode) > 0.0
	}
	start := -(window / 2)
	end := window - 1 - window / 2
	mut probe := coords.clone()
	for delta in start .. end + 1 {
		probe[axis] += delta
		value := binary_gather(input, probe, axis + 1, window, mode, require_all)
		probe[axis] -= delta
		if require_all && !value {
			return false
		}
		if !require_all && value {
			return true
		}
	}
	return require_all
}

fn binary_morphology(input NDArray, window int, mode BoundaryMode, erosion bool) NDArray {
	mut output := []f64{len: input.data.len}
	for index in 0 .. input.data.len {
		coords := coords_from_index(input.shape, index)
		foreground := binary_gather(input, coords, 0, window, mode, erosion)
		output[index] = if foreground { 1.0 } else { 0.0 }
	}
	return NDArray{output, input.shape.clone()}
}

// binary_erosion shrinks foreground samples to those whose entire hypercube
// window is foreground. window must be positive and odd.
pub fn binary_erosion(input NDArray, window int, mode BoundaryMode) !NDArray {
	if window <= 0 || window % 2 == 0 {
		return error('ndimage.binary_erosion: window must be positive and odd')
	}
	require_finite(input, 'ndimage.binary_erosion') or {
		return err
	}
	return binary_morphology(input, window, mode, true)
}

// binary_dilation expands foreground samples to their hypercube window.
// window must be positive and odd.
pub fn binary_dilation(input NDArray, window int, mode BoundaryMode) !NDArray {
	if window <= 0 || window % 2 == 0 {
		return error('ndimage.binary_dilation: window must be positive and odd')
	}
	require_finite(input, 'ndimage.binary_dilation') or {
		return err
	}
	return binary_morphology(input, window, mode, false)
}

// binary_opening erodes and then dilates, removing small foreground objects
// while preserving the shape of larger ones. window must be positive and odd.
pub fn binary_opening(input NDArray, window int, mode BoundaryMode) !NDArray {
	eroded := binary_erosion(input, window, mode) or {
		return err
	}
	return binary_dilation(eroded, window, mode)
}

// binary_closing dilates and then erodes, filling small background holes while
// preserving the shape of larger ones. window must be positive and odd.
pub fn binary_closing(input NDArray, window int, mode BoundaryMode) !NDArray {
	dilated := binary_dilation(input, window, mode) or {
		return err
	}
	return binary_erosion(dilated, window, mode)
}

// label assigns connected components using face-adjacent (4-neighbor in 2-D)
// connectivity. It returns the label array and the number of components.
pub fn label(input NDArray) !(NDArray, int) {
	require_finite(input, 'ndimage.label') or {
		return err
	}
	mut visited := []bool{len: input.data.len}
	mut labels := []int{len: input.data.len}
	mut next_label := 0
	for start in 0 .. input.data.len {
		if visited[start] || input.data[start] <= 0.0 {
			continue
		}
		next_label++
		mut queue := [start]
		visited[start] = true
		labels[start] = next_label
		for queue.len > 0 {
			current := queue.pop()
			coords := coords_from_index(input.shape, current)
			mut probe := coords.clone()
			for axis in 0 .. input.shape.len {
				for direction in [-1, 1] {
					probe[axis] += direction
					if probe[axis] < 0 || probe[axis] >= input.shape[axis] {
						probe[axis] -= direction
						continue
					}
					neighbor := array_offset(input.shape, probe)
					probe[axis] -= direction
					if visited[neighbor] || input.data[neighbor] <= 0.0 {
						continue
					}
					visited[neighbor] = true
					labels[neighbor] = next_label
					queue << neighbor
				}
			}
		}
	}
	mut converted := []f64{len: labels.len}
	for i, value in labels {
		converted[i] = f64(value)
	}
	return NDArray{converted, input.shape.clone()}, next_label
}
