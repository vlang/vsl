# Legendre polynomials

Evaluate the real Legendre polynomials `P_n(x)` for orders `n = 0..5` at
`x = 0.5`, then check the derivative identity
`(1 - x^2) P_n'(x) = n (P_{n-1}(x) - x P_n(x))` with a central difference.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/legendre/main.v
```

See the [`vsl.fun` API](../../fun/README.md) for the supported orders, domain,
and accuracy; associated Legendre functions are not part of this API.
