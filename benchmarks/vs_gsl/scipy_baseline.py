"""SciPy side of the special-function and ODE comparisons (special_bench.v, ode_bench.v).

Usage: scipy_baseline.py [special|ode|all]

Special functions are evaluated with ``scipy.special`` ufuncs on the same 100000-point grid
as the V and GSL programs (a vectorized call, which is how SciPy is used in practice; the V
and GSL sides loop over scalar calls). ODEs use ``scipy.integrate.solve_ivp`` with RK23 and
BDF at the same tolerances. Missing SciPy yields explicit ``skipped`` records.
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from bench_records import emit, peak_rss_kib, skipped, stats_fields, timed  # noqa: E402

POINTS = 100000
STRIDE = 1009
WARMUPS = 2
REPETITIONS = 9

# name, lo, hi, scipy function factory (given scipy.special)
SPECIAL = [
    ("erf", -4.0, 4.0, lambda s: s.erf),
    ("erfc", -4.0, 6.0, lambda s: s.erfc),
    ("gamma", 0.5, 20.0, lambda s: s.gamma),
    ("lgamma", 0.5, 50.0, lambda s: s.gammaln),
    ("digamma", 0.5, 50.0, lambda s: s.digamma),
    ("bessel_j0", 0.1, 50.0, lambda s: s.j0),
    ("bessel_j2", 0.1, 50.0, lambda s: (lambda x: s.jv(2, x))),
    ("ellipk", 0.0, 0.99, lambda s: s.ellipk),
    ("gammainc_a2.5", 0.01, 15.0, lambda s: (lambda x: s.gammainc(2.5, x))),
    ("betainc_a2_b3", 0.001, 0.999, lambda s: (lambda x: s.betainc(2.0, 3.0, x))),
]


def special_cases(np, scipy, special) -> None:
    index = np.arange(POINTS, dtype=np.float64)
    for name, lo, hi, factory in SPECIAL:
        case_id = f"special_{name}_{POINTS}"
        func = factory(special)
        # Same expression and evaluation order as the V and C grids.
        x = lo + (hi - lo) * (index + 0.5) / float(POINTS)
        values = func(x)
        if not np.all(np.isfinite(values)):
            emit({"suite": "special", "case": case_id, "impl": "scipy", "status": "fail",
                  "fail_reason": "non-finite value"})
            continue
        samples = timed(lambda: func(x), REPETITIONS, WARMUPS)
        rec = {
            "suite": "special", "case": case_id, "impl": "scipy", "status": "ok",
            "op": name, "dtype": "f64", "device": "cpu",
            "backend": "scipy.special (vectorized ufunc)",
            "shape": f"{POINTS} points in [{lo}, {hi}]",
            "threads": "1", "warmups": WARMUPS, "repetitions": REPETITIONS,
            "scipy_version": scipy.__version__, "numpy_version": np.__version__,
            "ns_per_eval": stats_fields(samples)["median_ms"] * 1e6 / POINTS,
            "checksum": float(values.sum()),
            "check_samples": [float(v) for v in values[::STRIDE]],
            "converged": 1.0,
            "peak_rss_kib": peak_rss_kib(),
        }
        rec.update(stats_fields(samples))
        emit(rec)


def ode_cases(np, scipy) -> None:
    from scipy.integrate import solve_ivp

    def lotka(_t, y):
        return [1.5 * y[0] - y[0] * y[1], y[0] * y[1] - 3.0 * y[1]]

    def stiff(t, y):
        return [-1000.0 * (y[0] - np.cos(t)) - np.sin(t)]

    def stiff_jac(_t, _y):
        return [[-1000.0]]

    jobs = [
        ("ode_lotka_volterra_rk23", "RK23", lotka, (0.0, 10.0), [10.0, 5.0], 1e-6, 1e-9, None,
         "solve_ivp(method='RK23'), rtol 1e-6, atol 1e-9", "Lotka-Volterra, t in [0, 10]"),
        ("ode_stiff_linear_implicit_euler", "BDF", stiff, (0.0, 1.0), [0.0], 1e-4, 1e-6, stiff_jac,
         "solve_ivp(method='BDF', analytic jac), rtol 1e-4, atol 1e-6",
         "y' = -1000 (y - cos t) - sin t, t in [0, 1]"),
    ]
    for case_id, method, f, span, y0, rtol, atol, jac, op, shape in jobs:
        kwargs = {"method": method, "rtol": rtol, "atol": atol}
        if jac is not None:
            kwargs["jac"] = jac

        def solve():
            return solve_ivp(f, span, y0, **kwargs)

        result = solve()
        if not result.success:
            emit({"suite": "ode", "case": case_id, "impl": "scipy", "status": "fail",
                  "fail_reason": f"solve_ivp: {result.message}"})
            continue
        samples = timed(solve, 200, 3)
        rec = {
            "suite": "ode", "case": case_id, "impl": "scipy", "status": "ok",
            "op": op, "dtype": "f64", "device": "cpu", "backend": f"scipy.integrate {method}",
            "shape": shape, "threads": "1", "warmups": 3, "repetitions": 200,
            "scipy_version": scipy.__version__,
            "n_calls": float(result.nfev), "n_steps": float(len(result.t) - 1),
            "converged": 1.0,
            "check_final_state": [float(v) for v in result.y[:, -1]],
            "peak_rss_kib": peak_rss_kib(),
        }
        rec.update(stats_fields(samples))
        emit(rec)


def main() -> int:
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    if which not in ("special", "ode", "all"):
        print("usage: scipy_baseline.py [special|ode|all]", file=sys.stderr)
        return 2
    try:
        import numpy as np
        import scipy
        from scipy import special
    except ImportError as error:
        reason = f"python dependency missing: {error}"
        if which in ("special", "all"):
            for name, _lo, _hi, _f in SPECIAL:
                emit(skipped("special", f"special_{name}_{POINTS}", "scipy", reason))
        if which in ("ode", "all"):
            for case_id in ("ode_lotka_volterra_rk23", "ode_stiff_linear_implicit_euler"):
                emit(skipped("ode", case_id, "scipy", reason))
        return 0
    if which in ("special", "all"):
        special_cases(np, scipy, special)
    if which in ("ode", "all"):
        ode_cases(np, scipy)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
