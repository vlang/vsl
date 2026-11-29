# Interpolation methods

Compare linear, natural/clamped cubic spline, and shape-preserving PCHIP
interpolators on the same four samples through the generic `Interpolator`
interface. For each method the example reports the value, derivative, and exact
integral over the sample range.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/interpolate_methods/main.v
```

See the [`vsl.interpolate` API](../../interpolate/README.md) for boundary
conditions, extrapolation policy, and numerical notes.
