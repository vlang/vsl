<div align="center">
  <p>
    <img
        width="188"
        height="188"
        src="https://raw.githubusercontent.com/vlang-science/vsl/main/static/vsl-logo.png"
        alt="VSL scientific computing logo"
    >
  </p>
  <h1>The V Scientific Library</h1>

[Vlang Science](https://github.com/vlang-science) |
[vlang.io](https://vlang.io) |
[Docs](https://vlang-science.github.io/vsl/) |
[API](https://vlang-science.github.io/vsl/api/) |
[Releases](https://github.com/vlang-science/vsl/releases) |
[Contributing](https://github.com/vlang-science/vsl/blob/main/CONTRIBUTING.md)

</div>

VSL is a V library to develop Artificial Intelligence and High-Performance Scientific Computations.

|                                      |                                |                |                       |
| :----------------------------------: | :----------------------------: | :------------: | :-------------------: |
|       ![][sierpinski_triangle]       | ![][mandelbrot_blue_red_black] |   ![][julia]   | ![][mandelbrot_basic] |
| ![][mandelbrot_pseudo_random_colors] |   ![][sierpinski_triangle2]    | ![][julia_set] |   ![][julia_basic]    |

## 📖 Docs

Visit the [VSL documentation portal](https://vlang-science.github.io/vsl/) and [API reference](https://vlang-science.github.io/vsl/api/) to know more about the supported features.

VSL is a Scientific Library with a great variety of different modules.
Although most modules offer pure-V definitions, VSL also provides modules
that wrap known C libraries among other backends that allow
high performance computing as an alternative.

This library contains essential functions for linear algebra computations
(operations between all combinations of vectors and matrices, eigenvalues and eigenvectors,
linear solvers) and the development of numerical methods (e.g. numerical quadrature).

Optionally, we link VSL with existent libraries written
in C and Fortran, such as Open BLAS and LAPACK.
These existing libraries have been fundamental for the development of high-performant
simulations over many years. We believe that it is possible to rewrite these
libraries in native V and at the same time achieve the same speed delivered by them, but at the same
time, we want to allow to the users of VSL the possibility to choose when to use these libraries
as a backend and when not. That is why each module documents the flags that allow this at the
time of use.

## 🚀 Installation

It is possible to optimize certain modules using different backends.
For this, there are some C dependencies that can be installed optionally.
If you want to use these C dependencies and other libraries,
the easiest way to work with VSL is via Docker.
Having Docker and VS Code installed, you can start developing powerful numerical simulations
using VSL in a matter of seconds. Furthermore, the best part of it is that it works on
Windows, Linux, and macOS out of the box.

### Quick, containerized (recommended!)

1. Install Docker
2. Clone <https://github.com/ulises-jeremias/hello-vsl>
3. Follow the instructions in the README.md file of the repository :ok_hand:

Done. And your system will remain "clean".

Our [Docker image](https://hub.docker.com/r/ulisesjeremias/vsl) also contains V and the V Tools for working with VS Code (or not).

## Install VSL locally

### Via vpm

```sh
v install vsl
```

### Via [vpkg](https://github.com/v-pkg/vpkg)

```sh
vpkg get https://github.com/vlang-science/vsl
```

Done. Installation completed.

## 🧪 Testing

To test the module, just type the following command:

```sh
v test ./vsl/static
```

## 👥 Contributors

<a href="https://github.com/vlang-science/vsl/contributors">
  <img src="https://contrib.rocks/image?repo=vlang-science/vsl"/>
</a>

Made with [contributors-img](https://contrib.rocks).

<!-- Images -->

[sierpinski_triangle]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/sierpinski_triangle.png
[mandelbrot_blue_red_black]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/mandelbrot_blue_red_black.png
[julia]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/julia.png
[mandelbrot_basic]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/mandelbrot_basic.png
[mandelbrot_pseudo_random_colors]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/mandelbrot_pseudo_random_colors.png
[sierpinski_triangle2]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/sierpinski_triangle2.png
[julia_set]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/julia_set.png
[julia_basic]: https://raw.githubusercontent.com/vlang-science/vsl/main/vcl/static/julia_basic.png
