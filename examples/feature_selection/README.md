# Leakage-safe feature selection

Use `SequentialForwardSelector` and `RFE` with a scorer that deliberately uses
only even-numbered rows. Odd rows act as a held-out set and never influence
selection, demonstrating the `SubsetScoreFn` contract.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/feature_selection/main.v
```

See the [`vsl.preprocessing` API](../../preprocessing/README.md) for selector
options and validation rules.
