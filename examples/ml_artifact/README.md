# Train, save, load, predict

Train a `LinReg` model, save it as a versioned JSON artifact, reload it, and
verify that predictions match the in-memory model. The artifact contains only
inference state and is validated on load.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/ml_artifact/main.v
```

See the [`vsl.ml` API](../../ml/README.md) for schema and validation details.
