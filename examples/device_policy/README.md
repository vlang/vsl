# Explicit device policy

Compare single, round-robin, and blocked device assignments on a synthetic
12-item workload, inspect uneven partition boundaries, and query backend
capability. No accelerator is required; this example only exercises policy and
partitioning.

Run it from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/examples/device_policy/main.v
```

See the [`vsl.compute` API](../../compute/README.md) for the explicit-opt-in
contract and remaining multi-device work.
