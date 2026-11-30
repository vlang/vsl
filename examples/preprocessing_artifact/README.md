# Scaler artifact and inference parity

Fit a `StandardScaler`, save it as a versioned artifact, reload it, and verify
that inference-time transforms match the in-memory scaler exactly.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/preprocessing_artifact/main.v
```

See the [`vsl.preprocessing` API](../../preprocessing/README.md) for validation
and supported scaler kinds.
