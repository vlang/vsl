# GSL migration example

A complete VSL workflow matching common GSL usage: evaluate a special function,
integrate an initial-value problem with an adaptive solver, and bracket a scalar
root with Brent's method. The example reports solver diagnostics rather than
just final values.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/migration_gsl/main.v
```

See the [migration guide](../../docs/migrations/gsl.md).
