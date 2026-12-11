<div align="center">
  <p>
    <img
        width="188"
        height="188"
        src="static/vsl-logo.svg"
        alt="VSL scientific computing logo"
    >
  </p>
  <h1>The V Scientific Library</h1>

[Vlang Science](https://github.com/vlang-science) |
[vlang.io](https://vlang.io) |
[Docs](https://vlang-science.github.io/vsl/) |
[API](https://vlang-science.github.io/vsl/api/) |
[Architecture](./docs/ARCHITECTURE.md) |
[ML Roadmap](./docs/ML_ROADMAP.md) |
[Examples](./examples/) |
[Releases](https://github.com/vlang-science/vsl/releases) |
[Contributing](CONTRIBUTING.md)

[![Mentioned in Awesome V][awesomevbadge]][awesomevurl]
[![VSL Continuous Integration][workflowbadge]][workflowurl]
[![Documentation Portal][deploydocsbadge]][deploydocsurl]
[![MegaLinter][megalinterbadge]][megalinterurl]
[![License: MIT][licensebadge]][licenseurl]
[![Modules][ModulesBadge]][ModulesUrl]
![Scientific Computing][ScientificComputingBadge]
![CUDA Optional][CudaOptionalBadge]
![Vulkan Optional][VulkanOptionalBadge]
[![VTL Powered][VtlPoweredBadge]][VtlPoweredUrl]
[![Performance Benchmarks][benchmarksbadge]][benchmarksurl]

</div>

```v ignore
import vsl.la as la

mut a := la.Matrix.new[f64](2, 2)
a.set(0, 0, 1.0)
a.set(1, 1, 2.0)
println(a.get(1, 1))
// 2.0
```

## 30-second quick start

```sh
v install --git https://github.com/vlang-science/vsl
```

Save as `quickstart.v`, then run with `v run quickstart.v`:

```v
module main

import vsl.blas

fn main() {
	x := [1.0, 2.0, 3.0, 4.0, 5.0]
	y := [6.0, 7.0, 8.0, 9.0, 10.0]
	println('dot product x·y = ${blas.ddot(x.len, x, 1, y, 1)}')
	println('euclidean norm ||x|| = ${blas.dnrm2(x.len, x, 1):.6f}')
}
```

Output (verified with V 0.5.3):

```text
dot product x·y = 130.0
euclidean norm ||x|| = 7.416198
```

VSL is a V library for AI and high-performance scientific computing.

VSL's numerical differentiation module was inspired by the GNU Scientific
Library (GSL). See GSL's
[`COPYING` file](https://github.com/ampl/gsl/blob/master/COPYING) for its
license. VSL remains licensed under the MIT License in [its `LICENSE`
file](./LICENSE).

<div align="center">

<a href="https://github.com/vlang-science/vtl">
  <img
    src="static/vtl-promo-banner.svg"
    alt="Build machine learning in V with VTL"
    width="100%"
  >
</a>

[Get started with VTL](https://github.com/vlang-science/vtl) ·
[VTL tutorials](https://github.com/vlang-science/vtl/tree/main/docs) ·
[ML roadmap](./docs/ML_ROADMAP.md)

</div>

<table>
  <tr>
    <td><img
      src="vcl/static/sierpinski_triangle.png" alt="Sierpinski triangle" width="160"
    ></td>
    <td><img
      src="vcl/static/mandelbrot_blue_red_black.png" alt="Mandelbrot fractal" width="160"
    ></td>
    <td><img src="vcl/static/julia.png" alt="Julia fractal" width="160"></td>
    <td><img
      src="vcl/static/mandelbrot_basic.png" alt="Basic Mandelbrot set" width="160"
    ></td>
  </tr>
  <tr>
    <td><img
      src="vcl/static/mandelbrot_pseudo_random_colors.png" alt="Colorful Mandelbrot set"
      width="160"
    ></td>
    <td><img
      src="vcl/static/sierpinski_triangle2.png" alt="Second Sierpinski triangle"
      width="160"
    ></td>
    <td><img src="vcl/static/julia_set.png" alt="Julia set" width="160"></td>
    <td><img src="vcl/static/julia_basic.png" alt="Basic Julia fractal" width="160"></td>
  </tr>
</table>

## 📖 Documentation

Visit the [VSL Portal](https://vlang-science.github.io/vsl/) and [VSL API Reference](https://vlang-science.github.io/vsl/api/) to explore all supported features and APIs.

<details>
  <summary>VSL architecture</summary>

  ![VSL modules and CPU and accelerator backends](docs/assets/vsl-architecture.png)

  [View SVG source](docs/assets/vsl-architecture.svg) · [PNG](docs/assets/vsl-architecture.png)
</details>

### Start Here

| Need | Go to |
|------|-------|
| Scientific computing overview | [Docs index](docs/README.md) |
| Repository architecture | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Working examples | [Examples catalog](examples/README.md) |
| ML/GPU release status | [ML roadmap](docs/ML_ROADMAP.md) · [Org Roadmap](https://github.com/orgs/vlang-science/projects/1) |
| SciPy/GSL capability coverage | [Parity tracker](docs/SCIPY_GSL_PARITY.md) |
| CUDA backend | [cuda/README.md](cuda/README.md) |
| Vulkan backend | [vulkan/README.md](vulkan/README.md) |
| Benchmarks | [benchmarks/README.md](benchmarks/README.md) |
| Tensor/autograd/NN layer | [VTL](https://github.com/vlang-science/vtl) |

VSL is a comprehensive Scientific Computing Library offering a rich ecosystem of
mathematical and computational modules. The library provides both pure-V
implementations and optional high-performance backends through established C and
Fortran libraries.

### 🔬 Core Capabilities

- **Linear Algebra**: Complete matrix and vector operations, eigenvalue
  decomposition, linear solvers
- **Machine Learning**: Clustering algorithms (K-means), classification (KNN),
  regression, and NLP tools
- **Numerical Methods**: Differentiation, integration, root finding, polynomial operations
- **Data Visualization**: Advanced plotting with Plotly-style API supporting 2D/3D charts
- **Scientific Computing**: FFT, statistical analysis, probability distributions
- **Parallel Computing**: MPI support and OpenCL acceleration
- **Data I/O**: HDF5 integration for scientific data formats

### ⚡ Performance Architecture

VSL provides flexible performance options:

- **Pure V Implementation**: High-performance, dependency-free BLAS/LAPACK implementations
- **Optimized Backends**: Optional integration with OpenBLAS, LAPACK, MPI,
  OpenCL (VCL), Vulkan Compute, and CUDA (cuBLAS/cuDNN) for maximum performance
- **GPU Acceleration**: OpenCL/VCL, Vulkan Compute, and CUDA support for
  computationally intensive operations

**Pure V BLAS/LAPACK** implementations deliver competitive performance while
eliminating external dependencies. Benchmark results demonstrate excellent
performance characteristics across a wide range of problem sizes.

Each module clearly documents compilation flags and backend requirements,
allowing
users to choose the optimal configuration for their specific use case.

### Compute Standardization

VSL compute backends are organized with a unified structure:

- `vsl/compute` — backend-agnostic dispatch API
- `vsl/vcl/compute` — OpenCL/VCL backend implementation
- `vsl/vulkan/compute` — Vulkan backend implementation
- `vsl/cuda/compute` — CUDA/cuBLAS/cuDNN backend (`-d cuda`; see [cuda/README](cuda/README.md))

The recommended integration point for downstream libraries is `vsl.compute`.

### Backend Status

For the V ML beta, the stable integration contract is the portable scientific
and `vsl.compute` surface used by downstream libraries. CUDA, Vulkan, and VCL
remain opt-in acceleration backends; they are valuable for early adopters, but
are not required for the default CPU beta path.

| Backend | Build flag | Highlights | Downstream use |
|---------|------------|------------|----------------|
| Pure V | none | Portable BLAS/LAPACK-style routines, `gemm`/`gemv`, elementwise ops, softmax, LayerNorm | Default path |
| C BLAS/LAPACK | `-d vsl_blas_cblas`, `-d vsl_lapack_lapacke` | Optimized CPU kernels | Heavy linear algebra |
| System CBLAS | `-d vsl_blas_generic_cblas` | Dense f32/f64 GEMM and GEMV; other BLAS routines use pure V | Linux fallback |
| OpenCL/VCL | module-specific | Cross-vendor GPU kernels and examples; not a beta gate | Experimental GPU path |
| CUDA | `-d cuda` | cuBLAS/cuDNN GEMM, activations, softmax, Conv2D, V-owned LayerNorm kernel (f32/f64) | VTL CUDA training |
| Vulkan | `-d vulkan` | GEMM, Conv2D im2col, elementwise ops, fused Adam shader | VTL f32 Vulkan training |

For neural networks, use [VTL](https://github.com/vlang-science/vtl): VSL owns the
compute primitives, and VTL owns tensors, autograd, layers, losses, optimizers,
datasets, and training loops.

## 🚀 Installation & Quick Start

VSL supports multiple installation methods and deployment options to fit
different development workflows.

### 📦 Package Manager Installation

**Via V's built-in package manager:**

```sh
v install vsl
```

**Via vpkg:**

```sh
vpkg get https://github.com/vlang-science/vsl
```

### 🐳 Docker Development Environment

For a pre-configured development environment with optional scientific
dependencies:

1. **Install Docker** on your system
2. **Clone the starter template:**

   ```sh
   git clone https://github.com/ulises-jeremias/hello-vsl
   cd hello-vsl
   ```

3. **Follow the setup instructions** in the template's README

This approach provides:

- Pre-configured environment with V, VSL, and all optional dependencies
- Cross-platform compatibility (Windows, Linux, macOS)
- Isolated development environment
- Access to optimized BLAS/LAPACK libraries

### 🔧 System Dependencies (Optional)

For enhanced performance, you can install optional system libraries:

- **OpenBLAS/LAPACK**: Linear algebra acceleration
- **OpenMPI**: Parallel computing support
- **OpenCL**: GPU acceleration
- **HDF5**: Scientific data format support

Refer to individual module documentation for specific compilation flags.

## 🧪 Testing

Use scoped tests during development to avoid compiling the whole scientific
stack at once:

```sh
cd ~/.vmodules
systemd-run --user --scope --quiet \
	--property=MemoryMax=768M --property=MemorySwapMax=0 -- \
	env VJOBS=2 v test ./vsl/blas ./vsl/la ./vsl/compute
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- env VJOBS=2 VSL_TEST_VULKAN=1 v -prod -d vulkan test \
	./vsl/vulkan/compute/adam_step_vulkan_test.v
```

For the repository test harness and optional GPU paths, see
[docs/ML_ROADMAP.md](docs/ML_ROADMAP.md) and [vulkan/README.md](vulkan/README.md).

## 📊 Performance Benchmarks

VSL includes comprehensive performance benchmarks using V's built-in `benchmark`
module. Run them from `~/.vmodules`; compile first and execute each resulting
binary separately.

```sh
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -no-parallel -cc gcc -prod -cflags "-march=native" -o /tmp/vsl-blas-bench \
	./vsl/benchmarks/blas_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 \
	/tmp/vsl-blas-bench
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -no-parallel -cc gcc -prod -cflags "-march=native" -o /tmp/vsl-lapack-bench \
	./vsl/benchmarks/lapack_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 \
	/tmp/vsl-lapack-bench
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -no-parallel -cc gcc -prod -cflags "-march=native" -d vsl_blas_cblas \
	-o /tmp/vsl-backend-bench ./vsl/benchmarks/compare_backends.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 \
	/tmp/vsl-backend-bench
```

Benchmark results show performance characteristics for:
- **BLAS Level 1**: Vector operations (dot product, norms, scaling)
- **BLAS Level 2**: Matrix-vector operations (GEMV, GER)
- **BLAS Level 3**: Matrix-matrix operations (GEMM, SYRK)
- **LAPACK**: Linear system solvers, factorizations, eigenvalue problems

See [benchmarks/README.md](./benchmarks/README.md) for detailed benchmark documentation.

## 👥 Contributors

<a href="https://github.com/vlang-science/vsl/contributors">
  <img src="https://contrib.rocks/image?repo=vlang-science/vsl" alt="VSL contributors"/>
</a>

Made with [contributors-img](https://contrib.rocks).

[awesomevbadge]: https://awesome.re/mentioned-badge.svg
[workflowbadge]: https://github.com/vlang-science/vsl/actions/workflows/ci.yml/badge.svg
[deploydocsbadge]: https://github.com/vlang-science/vlang-science.github.io/actions/workflows/deploy.yml/badge.svg
[benchmarksbadge]: https://github.com/vlang-science/vsl/actions/workflows/benchmarks.yml/badge.svg
[megalinterbadge]: https://github.com/vlang-science/vsl/actions/workflows/mega-linter.yml/badge.svg
[licensebadge]: https://img.shields.io/badge/License-MIT-blue.svg
[ModulesBadge]: https://img.shields.io/badge/modules-reference-027d9c?logo=v
[ScientificComputingBadge]: https://img.shields.io/badge/scientific-computing-027d9c
[CudaOptionalBadge]: https://img.shields.io/badge/CUDA-optional-76b900?logo=nvidia
[VulkanOptionalBadge]: https://img.shields.io/badge/Vulkan-optional-ac162c?logo=vulkan
[VtlPoweredBadge]: https://img.shields.io/badge/VTL-powered-027d9c?logo=v
[awesomevurl]: https://github.com/vlang/awesome-v/blob/master/README.md#scientific-computing
[workflowurl]: https://github.com/vlang-science/vsl/actions/workflows/ci.yml
[deploydocsurl]: https://vlang-science.github.io/vsl/
[benchmarksurl]: https://github.com/vlang-science/vsl/actions/workflows/benchmarks.yml
[megalinterurl]: https://github.com/vlang-science/vsl/actions/workflows/mega-linter.yml
[licenseurl]: https://github.com/vlang-science/vsl/blob/main/LICENSE
[ModulesUrl]: https://vlang-science.github.io/vsl/api/
[VtlPoweredUrl]: https://github.com/vlang-science/vtl
