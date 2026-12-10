# `vsl.float.decimal`

Exact decimal arithmetic for values that binary floating point cannot represent
exactly, such as monetary amounts. A `Decimal` is an arbitrary-precision integer
coefficient times a power of ten, kept normalized so trailing zero factors are
not stored.

```v
import vsl.float.decimal

a := decimal.Decimal.from_string('0.1')!
b := decimal.Decimal.from_string('0.2')!
println(a.add(b)) // 0.3

context := decimal.Context{
	precision: 10
	rounding:  .half_even
}
third := decimal.Decimal.one().divide(decimal.Decimal.from_int(3), context)!
println(third) // 0.3333333333
```

## Supported operations

- Construction: `Decimal.from_string`, `Decimal.from_int`, `Decimal.from_parts`,
  `Decimal.zero`, `Decimal.one`.
- Exact arithmetic: `add`, `subtract`, `multiply`, `negate`, `abs`. These never
  lose digits; exponent shifts are bounded by an internal limit.
- Division and rounding: `divide(value, context)` and `round_to(precision,
  mode)`, with the `RoundingMode` variants `half_even`, `half_up`, `half_down`,
  `toward_zero`, `away_from_zero`, `floor`, and `ceiling`.
- Comparison: `compare`, `equals`, `sign`, `is_zero`.
- Conversion: `to_string` (plain decimal notation) and `to_f64` (nearest binary
  approximation, saturating to signed infinity).

## Limits

Exponents are bounded to one million in magnitude, and parsed coefficients to
one million digits, so aligning operands cannot allocate an unbounded power of
ten. Out-of-range exponent arithmetic panics; parsing and division report
errors instead. NaN and infinity are not representable; operations that would
produce them return an error or saturate in `to_f64`.

The design rationale and staged plan are recorded in
[ADR-003](../../docs/adr/ADR-003-pluggable-number-representations.md).
