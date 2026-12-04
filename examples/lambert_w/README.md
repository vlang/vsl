# Lambert W functions

Evaluate both real branches of the Lambert W function, the inverse of
`w * exp(w)`: `lambert_w0` for `x >= -1/e` and `lambert_wm1` for
`-1/e <= x < 0`. Each line also prints the round trip `w * exp(w)` so the
large and small-argument behavior is visible.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/lambert_w/main.v
```

See the public doc comments in `fun/lambert.v` for domains, iteration
tolerances, and the omission of complex arguments.
