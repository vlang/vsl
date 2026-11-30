# Column-compressed sparse matvec

Build a CSC matrix with a triplet assembler, then compute `A*x` and `A^T*y`
directly from column-compressed storage without converting to dense form.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/sparse_csc_matvec/main.v
```

See the [`vsl.la` API](../../la/README.md) for validation rules and related
sparse operations.
