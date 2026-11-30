# scikit-learn migration example

A complete VSL workflow matching the common scikit-learn path: fit a scaler on
training rows, fit a `LogReg` classifier, evaluate it, save and reload its JSON
artifact with `ml.load_logreg_artifact`, and verify that reloaded predictions
match.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/migration_sklearn/main.v
```

See the [migration guide](../../docs/migrations/scikit-learn.md).
