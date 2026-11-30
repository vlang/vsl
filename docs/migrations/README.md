# Migration guides

These guides show complete, runnable VSL workflows for users arriving from
scikit-learn or GSL. Every code block is checked by `v check-md`, and the
companion programs run from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/migration_sklearn/main.v
v run ./vsl/examples/migration_gsl/main.v
```

- [From scikit-learn](scikit-learn.md)
- [From GSL](gsl.md)

Each guide separates APIs that exist today from planned parity gaps and links
the tracking issues. The [SciPy/GSL parity tracker](../SCIPY_GSL_PARITY.md)
remains the authoritative status table.
