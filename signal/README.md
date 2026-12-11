# `vsl.signal`

Portable signal-processing primitives that complement `vsl.fft`. APIs that take
sample arrays use `[]f64` in sample order and reject empty or non-finite inputs.
Window generators take an integer length instead and reject non-positive
lengths; `kaiser_window` also rejects negative or non-finite `beta`.

## Windows

`hann_window(n, sym)`, `hamming_window(n, sym)`, `blackman_window(n, sym)`,
`bartlett_window(n, sym)`, `boxcar_window(n)`, and `kaiser_window(n, beta)`.
`sym = true` uses the SciPy symmetric convention (endpoints included);
`sym = false` is periodic, for spectral analysis. Length one returns `[1.0]`.
The Kaiser window uses a convergent, overflow-safe exponentially scaled Bessel
`I0` ratio (so large `beta` keeps a finite centre value of 1) and `beta >= 0`.

## Convolution and correlation

```v ignore
pub enum ConvolveMode { full same valid }
pub fn convolve(a []f64, b []f64, mode ConvolveMode) ![]f64
pub fn correlate(a []f64, b []f64, mode ConvolveMode) ![]f64
```

`full` has length `len(a) + len(b) - 1`; `same` returns `len(a)` samples centered
in the full result; `valid` returns the overlap-only region. Convolution is a
direct `O(n*m)` sum with no padding or normalization. Correlation reverses the
second argument and then convolves.

## Filtering

`FilterState.new(b, a)` normalizes so `a[0] = 1` and holds the transposed
direct-form-II delay line. `step(sample)` advances it by one sample; `lfilter(b,
a, x)` filters a whole buffer from zero state. Coefficients follow the SciPy
convention `sum(a[k] y[n-k]) = sum(b[k] x[n-k])`. Chunked `step` calls produce
bit-identical output to one `lfilter` call.

`firwin_lowpass(num_taps, cutoff)` and `firwin_highpass(num_taps, cutoff)`
design symmetric Hamming-windowed FIR filters with `cutoff` in cycles per
sample (`0 < cutoff < 0.5`). Low-pass taps are normalized to unit DC gain and
high-pass taps to unit Nyquist gain; the high-pass design requires an odd tap
count. `filtfilt(b, a, x)` runs a filter forward and backward over odd-reflected
padding for (approximately) zero-phase output with squared magnitude response;
the input must be longer than three times the filter order.

```v
import vsl.signal

b := [f64(1.0)]
a := [f64(1.0), -0.5]
filtered := signal.lfilter(b, a, [f64(1.0), 1.0, 1.0])!
println(filtered)
```

## Haar wavelets

`haar_forward(values)` returns `(approximation, detail)` from one orthonormal
level. `haar_inverse(approximation, detail)` reconstructs `2 * len(approximation)`
samples. Odd input lengths are extended by repeating the last sample, which is
documented because the inverse cannot recover the original parity. Both
entrypoints reject non-finite inputs. Parseval's identity holds across the
transform; for odd-length inputs it applies to the extended input described
above, not to the original input.

See the [spectral analysis and filtering example](../examples/signal_filtering/README.md).
