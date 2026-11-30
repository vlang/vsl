# Probability calibration

Fit an isotonic calibrator to binary decision scores, inspect its pooled knots
and probabilities, then produce out-of-fold predictions with caller-supplied
folds so validation labels never influence fitting.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/metrics_calibration/main.v
```

See the [`vsl.metrics` API](../../metrics/README.md) for calibration conventions
and input validation.
