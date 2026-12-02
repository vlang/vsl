# Associated Legendre functions

Evaluate `P_l^m(x)` with the Condon-Shortley phase at small and large orders,
check the parity identity `P_l^m(-x) = (-1)^(l+m) P_l^m(x)`, and show that the
large-order diagonal is zero at `x = ±1`.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/associated_legendre/main.v
```

Supported inputs are integer `l >= m >= 0` and `|x| <= 1`; invalid parameters
return NaN. See the [`vsl.fun` API](../../fun/README.md) for method,
tolerances and intentional omissions.
