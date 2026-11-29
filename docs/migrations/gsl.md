# Migrating from GSL

GSL users typically work with function pointers and explicit workspace state.
VSL uses V structs and `!` results instead, but keeps the same numerical
conventions (parameter `m = k^2` for elliptic functions, row-major sample
order, explicit tolerances).

## End-to-end example

```v
import math
import vsl.fun
import vsl.ode

fn exponential(_ f64, state []f64, _ []f64) []f64 {
	return [state[0]]
}

period := 4.0 * fun.ellipk(0.5)! / math.sqrt(9.80665)
result := ode.solve_rk23(exponential,
	t_start:       0.0
	t_end:         1.0
	initial_state: [f64(1.0)]
	initial_step:  0.1
	max_step:      0.5
)!
println('period=${period}, y=${result.state[0]}, status=${result.status}')
```

Run the longer version, which reports solver diagnostics:

```sh
cd ~/.vmodules
v run ./vsl/examples/migration_gsl/main.v
```

## Concept mapping

| GSL | VSL | Notes |
| --- | --- | --- |
| `gsl_integration_qag` | `vsl.integrate` adaptive Gauss-Kronrod | Error estimates and evaluation limits |
| `gsl_odeiv2` | `vsl.ode.solve_rk23`, `solve_implicit_euler` | RK23 for non-stiff, implicit Euler for stiff |
| `gsl_root_fsolver_brent` | `vsl.roots.Brent`, `Bisection` | Status enums report termination reason |
| `gsl_multimin_fminimizer_nmsimplex2` | `vsl.roots.NelderMead` | Derivative-free |
| `gsl_multimin_fdfminimizer_bfgs` | `vsl.roots.BFGS` | Analytic gradient |
| `gsl_matrix` / `gsl_blas` | `vsl.la` | Optional BLAS/C backends |
| `gsl_spmatrix` | `vsl.la.CSRMatrix`, `CCMatrix` | CSR/CSC formats and iterative solvers |
| `gsl_sf_bessel_Jnu` | `vsl.fun.bessel_jv` | Real non-negative order |
| `gsl_sf_ellint_Kcomp` | `vsl.fun.ellipk` | Parameter convention `m = k^2` |
| `gsl_sf_erf`, `gsl_sf_gamma` | `vsl.fun.erf`, `vsl.fun.gamma` | Portable pure-V |
| `gsl_rng` | `vsl.random.RNG` | Seeded PCG32 with `split` / `fork` |

## Conventions and planned gaps

- Elliptic integrals and Jacobi functions use the parameter convention
  `m = k^2`, not the modulus `k`. See `fun/README.md`.
- The implicit Euler ODE method is A-stable but first order; it is not a
  replacement for GSL's higher-order stiff solvers.
- Fractional Y and K Bessel orders are not implemented yet —
  [#541](https://github.com/vlang/vsl/issues/541).
- Broader ODE families and general dense output remain in
  [#521](https://github.com/vlang/vsl/issues/521).
- Backend-dispatched sparse direct solvers are tracked in
  [#567](https://github.com/vlang/vsl/issues/567).
