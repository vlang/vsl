# Sparse Cholesky factorization

Factor a symmetric positive-definite tridiagonal CSR matrix once, then solve
two right-hand sides with the reusable factor and verify each solution with a
sparse matrix-vector product.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/sparse_cholesky/main.v
```

See the [`vsl.la` API](../../la/README.md) for validation and factorization
contracts.
