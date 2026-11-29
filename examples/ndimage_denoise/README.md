# N-dimensional image denoising

Apply a median filter, a Gaussian filter, and a Sobel gradient to a small
synthetic 5x5 image, then label its connected foreground components. All
operations are portable pure V and require no display.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/ndimage_denoise/main.v
```

See the [`vsl.ndimage` API](../../ndimage/README.md) for shape, boundary, and
connectivity conventions.
