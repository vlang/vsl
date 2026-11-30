# Fractional-order Bessel functions

Evaluate J and I at integer and fractional orders, then check the exact
half-order identity `J_{1/2}(x) = sqrt(2/(pi*x)) * sin(x)`.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/fractional_bessel/main.v
```

See the [`vsl.fun` API](../../fun/README.md) for order/domain limits and the
large-argument method.
