# Exponentially scaled modified Bessel functions

Evaluate `i0e`, `i1e`, `k0e` and `k1e` across small and large arguments, then
check the scaled Wronskian identity `I0e K1e + I1e K0e = 1/x`.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/scaled_bessel/main.v
```

The I functions accept finite `x` (NaN and infinity yield NaN); the K functions
require `x > 0`. See the [`vsl.fun` API](../../fun/README.md) for method,
tolerances and intentional omissions.
