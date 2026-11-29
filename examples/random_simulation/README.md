# Seeded simulation

Roll a die from a seeded PCG32 stream, derive reproducible independent streams
with `fork`, verify replay, and estimate the mean of a normal sample. The
example has no global random state, so rerunning it prints the same values.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/random_simulation/main.v
```

See the [`vsl.random` API](../../random/README.md) for reproducibility,
samplers, and numerical limitations.
