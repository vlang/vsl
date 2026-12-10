# Fractional-order Bessel functions

Evaluate J, I, Y and K at integer and fractional orders, then check the exact
half-order identity `J_{1/2}(x) = sqrt(2/(pi*x)) * sin(x)`. Y and K are shown
only at non-integer orders, since they reject orders within 1e-4 of an integer.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/fractional_bessel/main.v
```

See the [`vsl.fun` API](../../fun/README.md) for order/domain limits and the
large-argument method.
