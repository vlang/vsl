# `vsl.dist`

`vsl.dist` provides histogram binning, density estimates, and text rendering
for numeric samples. `Histogram` stores finite, strictly increasing bin
boundaries and counts. Bins are left-closed and right-open, except the last bin
includes its right boundary, matching NumPy histogram edge semantics.

| API | Purpose |
| --- | --- |
| `Histogram.new(stations)` | Create a histogram from bin boundaries. |
| `find_bin(x)` | Return the matching bin index, `-1` when outside the range, or an error for invalid edges/NaN. |
| `count(values, clear)` | Count values, optionally resetting prior counts first. |
| `count_with_policy(values, clear, policy)` | Count finite values using `stats.NonFinitePolicy`; return the sample count for density normalization. |
| `gen_labels(format)` | Format the bins as display labels. |
| `density(nsamples)` | Estimate per-bin density using each bin's width and the total sample count. |
| `density_area(nsamples)` | Integrate the density estimate across all bins. |
| `text_hist(labels, counts, barlen)` | Render labeled counts as a text chart. |
| `build_text_hist(...)` | Build a histogram and render it in one call. |

```v
import vsl.dist

mut histogram := dist.Histogram.new([0.0, 1.0, 2.0, 3.0])
histogram.count([0.2, 0.7, 1.4, 2.8], true)!
labels := histogram.gen_labels('%g')!
println(dist.text_hist(labels, histogram.counts, 0)!)
println(histogram.density(4)!)
```

For non-uniform bins, each density is `count / (sample_count * bin_width)`.
Values outside the bin range still contribute to `sample_count`; therefore
`density_area` is the fraction of samples that fell within the histogram range.
`count_with_policy` returns the number of finite observations, including those
outside the bin range; pass that count to `density` when using `.omit`. It keeps
existing counts unchanged on rejected inputs. Its `.propagate` mode returns an
error when a non-finite value appears because integer bin counts cannot
represent propagated NaN. Weighted histogram counts and automatic bin
selection expose matching `*_with_policy` variants; omitted weighted pairs do
not contribute to bins or the returned normalization weight.
The legacy unweighted `Histogram.count` rejects NaN but treats infinities as
out-of-range observations. Legacy weighted histogram counting rejects all
non-finite values and weights; automatic bin selection rejects non-finite
samples.

See the [histogram example](../examples/dist_histogram/README.md) and
[`hist.v`](hist.v) for formatting and boundary behavior.

## Seeded random numbers and distributions

`vsl.dist` also provides independent, reproducible random streams and common
distribution samplers without global state.

`RNG.new(seed)` creates a PCG32 generator (XSH-RR output, splitmix64 seeding).
A given seed reproduces the same sequence for the documented algorithm version.
Each generator owns its state, so two streams never interfere. `uniform()`
returns a draw strictly inside `(0, 1)` using 52 bits of precision, whose
`+0.5` offset stays exact and whose maximum is `1 - 2^-53`; logarithms of draws
are always finite. The 52-bit construction defines the seed-to-output mapping.

```v
import vsl.dist

mut rng := dist.RNG.new(42)
value := rng.uniform() // strictly in (0, 1)
whole := rng.integer(1, 6)! // inclusive range
standard_normal := rng.normal() // Box-Muller with a cached spare
```

`split()` derives a child stream from the parent's next 64-bit draw, advancing
the parent. `fork(index)` derives a child from the parent's seed plus an index
without advancing it; it takes a read-only receiver, so many named streams are
reproducible.

Samplers take `mut rng` as their first argument:

- `uniform_sample(rng, low, high)`, `normal_sample(rng, mu, sigma)`,
  `exponential_sample(rng, lambda)`
- `gamma_sample(rng, shape, scale)`, `beta_sample(rng, a, b)`
- `binomial_sample(rng, n, p)`, `poisson_sample(rng, lambda)`

Density and distribution functions are pure: `normal_pdf`, `normal_cdf`,
`exponential_pdf`, `exponential_cdf`, `uniform_pdf`, `uniform_cdf`.

```v
import vsl.dist

mut rng := dist.RNG.new(7)
draw := dist.normal_sample(mut rng, 10.0, 2.0)!
probability := dist.normal_cdf(1.96, 0.0, 1.0)!
println('draw=${draw}, P(Z<=1.96)=${probability:.6f}')
```

### Numerical limitations and supported bounds

- `gamma_sample` uses Marsaglia-Tsang rejection for `shape >= 1` and the boost
  trick below it; its accuracy is not guaranteed for extreme shapes.
- `beta_sample` forms the gamma ratio in log space, so shapes below 1 (where
  the boost factor underflows) and very large shapes remain finite in `(0, 1)`.
- `binomial_sample` is exact but `O(n)` Bernoulli trials. It accepts
  `0 <= n <= 1000000` and rejects larger `n` instead of stalling; large `n`
  needs a normal or Poisson approximation.
- `poisson_sample` uses the product method below `lambda = 30` and a rounded
  normal approximation above it; the large-rate branch is explicitly an
  approximation, so skewness near `lambda = 30` is not exact. It accepts
  `0 < lambda <= 1e9`, a bound representable as an `int` on every build, and
  rejects larger finite rates.
- All samplers reject non-finite or out-of-domain parameters.

See the [simulation example](../examples/random_simulation/README.md).
