# `vsl.compute`

`vsl.compute` is a backend-selection and dispatch API over flat `[]f64`
buffers. A `ComputeContext` chooses `.auto`, `.cpu`, `.cuda`, `.vulkan`, or
`.vcl`; `available_backends()` reports backends enabled in the current build.
Accelerator backends require their matching V compile-time define and native
runtime dependencies. The portable CPU implementation uses V loops.

```v
import vsl.compute

fn main() {
	ctx := compute.new_context(.cpu)
	c := compute.gemm(ctx, [1.0, 2, 3, 4], [5.0, 6, 7, 8], 2, 2, 2)!
	assert c == [19.0, 22, 43, 50]
	image := [f64(1), 2, 3, 4, 5, 6, 7, 8, 9]
	filter := [f64(1), 0, 0, 1]
	features := compute.conv2d(ctx, image, filter, 1, 3, 3, 1, 1, 2, 2, 1, 1)!
	assert features == [6.0, 8, 12, 14]
}
```

Public dispatch functions are:

| Operations | API |
| --- | --- |
| Matrix multiplication | `gemm`, `gemv` |
| Elementwise | `relu`, `sigmoid`, `tanh`, `add_vec`, `mul_vec`, `add_scalar`, `mul_scalar` |
| Normalization and convolution | `softmax`, `layernorm`, `conv2d` |
| Capability query | `available_backends()`, `op_supported(backend, operation)` |

`gemm` expects row-major `A[m,k]` and `B[k,n]`. `conv2d` performs unpadded
NCHW convolution: input `[batch,in_ch,in_h,in_w]`, kernel
`[out_ch,in_ch,k_h,k_w]`, and output `[batch,out_ch,out_h,out_w]`. It requires
positive channels, spatial sizes, kernel sizes, and strides; batch may be zero.
Implemented operations are backend-specific: check `available_backends()` for
build availability and `op_supported` for the declared operation list, then
handle returned errors. These queries do not inspect runtime device capabilities.
For runtime-specific accelerator support, query the instantiated
`ComputeBackend.supports` method; for example, CUDA LayerNorm returns `false`
unless the device has cuDNN and the build includes its LayerNorm implementation.
A strict CUDA context returns an error rather than silently using CPU LayerNorm
when that GPU implementation is unavailable. The portable CPU backend implements
convolution alongside GEMM/GEMV, activations, vector/scalar arithmetic, softmax,
and layer normalization.

The `auto` preference selects a backend compiled into the build, in the order
Vulkan, VCL, CUDA, then CPU. It does not benchmark devices. For an explicitly
selected backend that is not compiled in, a non-strict context falls back to
CPU while a strict context returns an error. Device initialization failures
still propagate to the caller.

## Device policy and partitioning

`DevicePolicy` and `DevicePolicyConfig` make device choice explicit. Policies are
`.single`, `.round_robin`, and `.blocked`; `partition_range(total, parts)` returns
deterministic contiguous ranges with earlier ranges taking the extra items when
the split is uneven. `device_capability(backend, count)` is a query only, and
`dispatch(ctx, config, total, work)` gathers callback results in work-item order.

No operation splits work implicitly: a policy must be supplied. The callback is
invoked sequentially so gathering is deterministic; actual multi-device
execution with transfers, synchronization, and uneven-workload recovery remains
open in [#525](https://github.com/vlang-science/vsl/issues/525). The tests use the
portable CPU backend and fake device sets to validate policy and partition
boundaries without accelerator hardware.

```v
import vsl.compute

config := compute.new_device_policy(.round_robin, 4, 0)!
println(config.assignments(6)!)
```

## Numerical stress fixtures

`stress_test.v` shares deterministic, seeded fixtures across operation families
instead of relying on a few small smoke inputs. It covers GEMM and GEMV at
shapes up to `29x37` and `17x23x31`, elementwise activations over 4096 values,
vector/scalar arithmetic over 1024 values, softmax and layer normalization over
512 values, and a 1x1 convolution that has an analytic scaling result. Softmax
and layer normalization are checked elementwise against a numerically stable
shifted-softmax reference and a non-trivial `gamma`/`beta` layer-norm reference;
an all-zero vector cannot pass. Each family uses an operation-specific tolerance
(for example, GEMM scales with the inner dimension `k`).

Every family dispatches through `new_context(backend)` for each entry in
`available_backends()` instead of calling `new_cpu_backend()` directly. CPU is
always verified; a compiled-in accelerator without a usable device, or a
backend that does not implement an operation, is skipped with an explicit
diagnostic rather than reported as a pass. Assertion messages include the
fixture seed, shape, tolerance, backend name, and the list of compiled-in
backends, so a failure identifies the exact input. Results observed locally are
not a claim about hosted CI coverage; see
[#527](https://github.com/vlang-science/vsl/issues/527) for the broader cross-backend
matrix.

Backend guides: [Vulkan](../vulkan/README.md), [VCL/OpenCL](../vcl/README.md),
and [CUDA](../cuda/README.md). For the older low-level helpers, see
[`gemm.v`](gemm.v) and [`elementwise.v`](elementwise.v).
