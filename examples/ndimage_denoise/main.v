module main

import vsl.ndimage

fn main() {
	mut pixels := []f64{len: 25, init: 0.0}
	for i in 0 .. 25 {
		pixels[i] = 0.0
	}
	pixels[6] = 1.0
	pixels[12] = 1.0
	pixels[18] = 1.0
	pixels[2] = 0.0
	image := ndimage.NDArray.new([5, 5], pixels) or {
		eprintln('image construction failed: ${err}')
		return
	}

	filtered := ndimage.median_filter(image, 3, .nearest) or {
		eprintln('median filter failed: ${err}')
		return
	}
	smoothed := ndimage.gaussian_filter(image, 1.0, .nearest) or {
		eprintln('Gaussian filter failed: ${err}')
		return
	}
	gradient := ndimage.sobel_filter(image, 0, .nearest) or {
		eprintln('Sobel failed: ${err}')
		return
	}
	labels, count := ndimage.label(image) or {
		eprintln('labeling failed: ${err}')
		return
	}

	println('Median-filtered column 2: ${filtered.data[2]}, ${filtered.data[7]}, ${filtered.data[12]}')
	println('Gaussian center: ${smoothed.value([2, 2])!}')
	mut gradient_sum := 0.0
	for value in gradient.data {
		gradient_sum += value
	}
	println('Sobel horizontal sum: ${gradient_sum}')
	println('Connected components: ${count}')
	println('Label at first foreground pixel: ${labels.data[6]}')
}
