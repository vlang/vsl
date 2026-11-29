# Seeded random numbers and distributions

`vsl.random` provides independent, reproducible random streams and common
distribution samplers without global state.

## Generator

`RNG.new(seed)` creates a PCG32 generator (XSH-RR output, splitmix64 seeding).
A given seed reproduces the same sequence; the algorithm and seed-to-state
mapping are part of the reproducibility contract. Each generator owns its
state, so two streams never interfere.

```v
import vsl.random

mut rng := random.RNG.new(42)
value := rng.uniform() // strictly in (0, 1)
whole := rng.integer(1, 6)! // inclusive range
standard_normal := rng.normal() // Box-Muller with a cached spare
```

`split()` derives a child stream from the parent's next 64-bit draw, advancing
the parent. `fork(index)` derives a child from the parent's seed plus an index
without advancing it, which makes many named streams reproducible.

## Distributions

Samplers take `mut rng` as their first argument:

- `uniform_sample(rng, low, high)`, `normal_sample(rng, mu, sigma)`,
  `exponential_sample(rng, lambda)`
- `gamma_sample(rng, shape, scale)`, `beta_sample(rng, a, b)`
- `binomial_sample(rng, n, p)`, `poisson_sample(rng, lambda)`

Density and distribution functions are pure: `normal_pdf`, `normal_cdf`,
`exponential_pdf`, `exponential_cdf`, `uniform_pdf`, `uniform_cdf`.

```v
import vsl.random

mut rng := random.RNG.new(7)
draw := random.normal_sample(mut rng, 10.0, 2.0)!
probability := random.normal_cdf(1.96, 0.0, 1.0)!
println('draw=${draw}, P(Z<=1.96)=${probability:.6f}')
```

## Numerical limitations

- `uniform()` uses 53 bits and returns an open interval, so logarithms of draws
  are always finite.
- `gamma_sample` uses Marsaglia-Tsang rejection for `shape >= 1` and the boost
  trick below it; its accuracy is not guaranteed for extreme shapes.
- `binomial_sample` is `O(n)` Bernoulli trials; large `n` should use a normal or
  Poisson approximation.
- `poisson_sample` uses the product method below `lambda = 30` and a rounded
  normal approximation above it; the large-rate branch is explicitly an
  approximation. It rejects `lambda` above half of `max_int` (about 4.6e18 on
  64-bit `int` builds), because the returned count must fit in an `int`.
- All samplers reject non-finite or out-of-domain parameters.

See the [simulation example](../examples/random_simulation/README.md).
