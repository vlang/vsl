# ADR-003: Pluggable Number Representations for Scientific Code

**Status:** Proposed (design discussion for a maintainer decision)

**Tracks:** [vlang-science/vsl#605](https://github.com/vlang-science/vsl/issues/605).
Related: [vsl#65](https://github.com/vlang-science/vsl/issues/65) (correctly rounded
elementary functions), [vtl#732](https://github.com/vlang-science/vtl/issues/732)
(unified dtype model), [vtl#747](https://github.com/vlang-science/vtl/issues/747)
(non-numeric dtypes).

## Context

VSL's public numeric surface is built on `f64` and `f32`: `la.Matrix[T]`,
`vsl.float.float64` kernels, `dist`, `stats`, `fun`, and the `compute` backends.
VTL adds a generic `Tensor[T]` whose element types are constrained to V's
built-in numeric types. Binary floating point is the right default for
scientific computing, but it cannot represent decimal fractions exactly:
`0.1 + 0.2 != 0.3`, and monetary or regulatory calculations need exact decimal
rounding. Users with those needs currently have to leave the library.

VSL already contains pieces of a multi-precision story:

- `float/float64/dd.v` implements double-double arithmetic (~106 bits) for
  compensated sums, products, and the correctly rounded elementary functions.
- `float/float32` and `float/float64` contain compensated reduction helpers.
- `fun` uses high-precision series and reference fixtures generated with
  external tools (mpmath) in tests.

What is missing is a decision about how a *non-f64* number type participates in
the public API without disturbing the fast paths.

## Requirements

1. Exact decimal arithmetic with a documented precision and round-half-even,
   sufficient for money and unit-conversion workloads.
2. Opt-in: the default `f64` paths keep their current code and performance.
3. Algorithms that are representation-agnostic (matrix products, reductions,
   descriptive statistics, root finding) can be instantiated for a new type
   without rewriting each one.
4. A clear interop boundary if external libraries (decNumber, MPFR, GMP) are
   ever used.
5. No silent coercion: mixing decimal and binary floats must be an explicit
   conversion.

## Options Considered

### Option A: V-native decimal struct in `float/decimal`

Add a `Decimal` struct (integer coefficient plus base-10 exponent, or a
`[]u32` coefficient for arbitrary precision) with `+`, `-`, `*`, `/`,
comparisons, and explicit rounding. V allows operator overloading on structs
declared in the same module, so `a + b` works for `Decimal`.

- Pros: no native dependency, portable (the winning property on Windows and
  WASM), testable against Python `decimal` fixtures, and independent of the
  V compiler's built-in numeric set.
- Cons: we own the arithmetic and its rounding bugs; big-integer division is
  slow compared with hardware `f64`; it duplicates some of `big.int` unless we
  build on the standard library's `math.big`.

### Option B: Make algorithms generic over a number constraint

Parameterize `la`, `stats`, and `fun` helpers as `fn solve[T](...)` with the
operations the algorithm actually needs (`+`, `-`, `*`, `/`, `<`). V
monomorphizes generics, so each instantiation stays specialized with no boxing.

- Pros: one implementation serves `f64`, `f32`, `Decimal`, and double-double;
  no interface dispatch in hot loops.
- Cons: V generics require every operation to type-check per instantiation, so
  a type missing one operator fails at the call site; generic code cannot use
  SIMD intrinsics specialized to `f64` without `$if T is f64` branches; every
  audited function needs before/after benchmarks to prove the specialization
  did not regress.
- Cons: not every algorithm can be generic - LAPACK and BLAS backends are
  intrinsically `f32`/`f64`.

### Option C: External arbitrary-precision bindings behind build flags

Bind MPFR or decNumber in `_d_<flag>.v` / `_notd_<flag>.v` pairs, following the
existing conditional-compilation policy.

- Pros: mature, correctly rounded, arbitrary precision; useful for generating
  reference fixtures for `fun` tests.
- Cons: native dependency for every user and CI runner; MPFR is LGPL; Windows
  builds need a prebuilt library; it moves a core capability outside V's safety.
  Appropriate as an *optional* high-precision reference backend, not as the
  primary decimal type.

### Option D: Document the boundary and do nothing

State that VSL is a binary floating-point library and point users to an
external package.

- Pros: zero cost and zero risk.
- Cons: the decimal use case is common enough that the issue exists; a
  documented boundary alone was already rejected by keeping #605 open.

## Decision (proposed)

Adopt a staged combination:

1. **Phase 1 - V-native decimal.** Add `float/decimal` with a `Decimal` type
   backed by `math.big` integers and a base-10 exponent, implementing exact
   `+`, `-`, `*`, division with an explicit precision and rounding mode,
   comparison, parsing, and formatting. Define NaN/Infinity as an explicit
   variant or as errors - not as silent zeros - and document the choice.
2. **Phase 2 - Generic where it is proved safe.** Convert a deliberately small,
   audited set of algorithms (starting with `stats` reductions and
   dense-matrix products in `la`) to generic constraints, gated by benchmark
   evidence that `f64` instantiations are unchanged.
3. **Phase 3 - Optional reference backend.** Add MPFR behind
   `-d vsl_mpfr` only for test/reference generation, never for the default
   build.
4. **VTL coordination.** Extending `Tensor[T]`'s element constraint to a new
   type is a separate paired issue in `vlang-science/vtl` (see #732), because
   `Real` is a closed sum type.

## Consequences

- Positive: exact decimal arithmetic becomes available without touching existing
  kernels; generic algorithms reduce future duplication; the reference backend
  improves test evidence for #65.
- Negative: a second arithmetic implementation to maintain and audit; generic
  refactors of hot code carry regression risk and need benchmarks.
- Risk: operator overloading on `Decimal` may interact poorly with V's generic
  constraints; Phase 1 prototype must verify `fn f[T](x T) T` compiles for
  `Decimal` before Phase 2 starts.

## Validation Plan

- Property tests for `Decimal` against Python's `decimal` module with fixed
  precision and round-half-even fixtures (addition, multiplication, division,
  rounding boundaries, negative zero).
- Exactness tests for classic cases (`0.1 + 0.2 == 0.3`, `1.0 / 3.0` at the
  documented precision).
- For generic refactors: identical `f64` outputs bit-for-bit on the existing
  test suites, plus before/after benchmark evidence per `AGENTS.md` Section 8.
- `python3 tools/audit_public_docs.py --summary` must stay at
  `missing_public_docs=0`.
