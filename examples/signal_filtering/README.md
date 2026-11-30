# Spectral tapering and signal filtering

Apply a Hann window, a moving-average convolution, an exponential IIR smooth,
and a one-level Haar threshold to a deterministic noisy signal. The example
prints RMS error against the known clean signal for each method and runs without
a browser or display.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/signal_filtering/main.v
```

See the [`vsl.signal` API](../../signal/README.md) for output-length and
coefficient conventions.
