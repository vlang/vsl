# `vsl.ndimage`

Portable N-dimensional array filtering and morphology. The module is pure V and
does not depend on FFT or native backends.

## Arrays and boundaries

`NDArray.new(shape, values)` builds a row-major array from an `[]int` shape and
a flat `[]f64` value slice. `value(coords)` reads in-range samples; `sample(coords,
mode)` applies a boundary mode when coordinates fall outside an axis:

| mode | behavior |
| --- | --- |
| `.constant` | out-of-range samples are zero |
| `.nearest` | clamp to the edge sample |
| `.reflect` | reflect without repeating the edge |
| `.mirror` | reflect including the edge |
| `.wrap` | periodic wrap-around |

## Filters

- `gaussian_filter(array, sigma, mode)` — separable normalized Gaussian with
  radius `ceil(3 * sigma)` on every axis.
- `uniform_filter(array, window, mode)` — separable box mean over a hypercube
  window.
- `median_filter(array, window, mode)` — median over an odd hypercube window.
- `maximum_filter` / `minimum_filter(array, window, mode)` — extrema over an odd
  hypercube window.
- `percentile_filter(array, window, percentile, mode)` — linearly interpolated
  percentile (0–100) over an odd hypercube window; 50 equals the median.
- `laplace_filter(array, mode)` — sum of the `[1,-2,1]` second difference along
  every axis.
- `sobel_filter(array, axis, mode)` — `[-1,0,1]/2` derivative on `axis` with
  `[1,2,1]/4` smoothing elsewhere; every axis needs at least three samples.

## Morphology and labeling

Values greater than zero are foreground. `binary_erosion`, `binary_dilation`,
`binary_opening`, and `binary_closing` use an odd hypercube structuring element.
`label(array)` returns a label array and the component count, using
face-adjacent neighbors (4-connected in 2-D).

```v
import vsl.ndimage

mut pixels := []f64{len: 9, init: 0.0}
pixels[4] = 1.0
image := ndimage.NDArray.new([3, 3], pixels)!
denoised := ndimage.median_filter(image, 3, .nearest)!
labels, count := ndimage.label(denoised)!
println('components=${count}, center=${labels.value([1, 1])!}')
```

Current limitations: one scalar sigma and one shared window size per call, and
face connectivity only for labeling. See the
[image processing example](../examples/ndimage_denoise/README.md).
