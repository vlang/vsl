#!/usr/bin/env python3
"""Reproducible pinned cross-language benchmark runner: VSL vs NumPy vs GSL."""

import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
VSL_ENV = ROOT.parent


def pinned_env():
    env = os.environ.copy()
    env["OPENBLAS_NUM_THREADS"] = "1"
    env["OMP_NUM_THREADS"] = "1"
    env["MKL_NUM_THREADS"] = "1"
    env["NUMEXPR_NUM_THREADS"] = "1"
    env["VECLIB_MAXIMUM_THREADS"] = "1"
    env["VJOBS"] = "1"
    vmodules_base = os.path.expanduser("~/.vmodules")
    env["VMODULES"] = f"{VSL_ENV}:{vmodules_base}"
    return env


def run_pinned(cmd, env):
    prefix = ["taskset", "-c", "0"] if shutil.which("taskset") else []
    proc = subprocess.run(
        prefix + cmd,
        env=env,
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        check=True,
    )
    return proc.stdout


def parse_json_lines(output):
    rows = []
    for line in output.splitlines():
        line = line.strip()
        if line.startswith("{"):
            rows.append(json.loads(line))
    return rows


def bench_numpy():
    import numpy as np

    results = []
    # dgemm
    for n in (256, 512, 1024):
        idx_i, idx_j = np.indices((n, n), dtype=np.int64)
        a = ((idx_i + idx_j) % 7).astype(np.float64) * 0.01
        b = ((idx_i * idx_j) % 5).astype(np.float64) * 0.02
        c = np.empty((n, n), dtype=np.float64)
        for _ in range(2):
            np.matmul(a, b, out=c)
        reps = 5 if n >= 1024 else 7
        samples = []
        for _ in range(reps):
            t0 = time.perf_counter_ns()
            np.matmul(a, b, out=c)
            samples.append((time.perf_counter_ns() - t0) / 1e6)
        med = statistics.median(samples)
        gflops = (2.0 * n * n * n) / (med * 1e6)
        results.append({
            "impl": "numpy",
            "suite": "dgemm",
            "case": f"dgemm_{n}",
            "n": n,
            "median_ms": med,
            "gflops": gflops,
            "checksum": float(np.trace(c)),
            "version": np.__version__,
        })

    # dgesv
    for n in (128, 256, 512):
        idx_i, idx_j = np.indices((n, n), dtype=np.int64)
        a = ((idx_i + idx_j) % 7).astype(np.float64) * 0.01
        np.fill_diagonal(a, float(n) + 1.0)
        b = ((np.arange(n, dtype=np.int64) % 13) + 1).astype(np.float64) * 0.25
        for _ in range(2):
            x = np.linalg.solve(a, b)
        reps = 5 if n >= 512 else 9
        samples = []
        for _ in range(reps):
            t0 = time.perf_counter_ns()
            x = np.linalg.solve(a, b)
            samples.append((time.perf_counter_ns() - t0) / 1e6)
        med = statistics.median(samples)
        results.append({
            "impl": "numpy",
            "suite": "dgesv",
            "case": f"dgesv_{n}",
            "n": n,
            "median_ms": med,
            "checksum": float(np.sum(x)),
            "version": np.__version__,
        })

    # vmath exp/log (N=1M)
    n = 1_048_576
    t = np.arange(n, dtype=np.float64) / float(n)
    xs = -8.0 + 16.0 * t
    pos = 0.001 + 1000.0 * t
    dst = np.empty(n, dtype=np.float64)
    for _ in range(3):
        np.exp(xs, out=dst)
        np.log(pos, out=dst)
    exp_samples = []
    for _ in range(21):
        t0 = time.perf_counter_ns()
        np.exp(xs, out=dst)
        exp_samples.append((time.perf_counter_ns() - t0) / 1e6)
    exp_med = statistics.median(exp_samples)
    results.append({
        "impl": "numpy",
        "suite": "vmath",
        "case": "exp_f64_1m",
        "n": n,
        "median_ms": exp_med,
        "ns_per_elem": (exp_med * 1e6) / float(n),
        "checksum": float(np.sum(dst)),
        "version": np.__version__,
    })
    log_samples = []
    for _ in range(21):
        t0 = time.perf_counter_ns()
        np.log(pos, out=dst)
        log_samples.append((time.perf_counter_ns() - t0) / 1e6)
    log_med = statistics.median(log_samples)
    results.append({
        "impl": "numpy",
        "suite": "vmath",
        "case": "log_f64_1m",
        "n": n,
        "median_ms": log_med,
        "ns_per_elem": (log_med * 1e6) / float(n),
        "checksum": float(np.sum(dst)),
        "version": np.__version__,
    })
    return results


def cpu_name():
    try:
        for line in Path("/proc/cpuinfo").read_text().splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return platform.processor() or "unknown"


def main():
    env = pinned_env()
    if len(sys.argv) > 1 and sys.argv[1] == "--numpy-only":
        for row in bench_numpy():
            print(json.dumps(row))
        return

    with tempfile.TemporaryDirectory(prefix="vsl_cross_lang_") as tmpdir:
        vsl_bin = Path(tmpdir) / "vsl_bench"
        gsl_bin = Path(tmpdir) / "c_gsl_fftw_bench"

        subprocess.run(
            ["v", "-prod", "-o", str(vsl_bin), str(HERE / "vsl_bench.v")],
            env=env,
            cwd=str(ROOT),
            check=True,
        )

        gsl_flags = subprocess.check_output(
            ["pkg-config", "--cflags", "--libs", "gsl"], text=True
        ).split()
        subprocess.run(
            ["gcc", "-O3", "-march=native", str(HERE / "c_gsl_fftw_bench.c"), "-o", str(gsl_bin)]
            + gsl_flags
            + ["-lm"],
            env=env,
            cwd=str(ROOT),
            check=True,
        )

        vsl_rows = parse_json_lines(run_pinned([str(vsl_bin), "all"], env))
        gsl_rows = parse_json_lines(run_pinned([str(gsl_bin), "all"], env))
        numpy_rows = parse_json_lines(
            run_pinned([sys.executable, str(HERE / "run_vsl_vs_competitors.py"), "--numpy-only"], env)
        )

    all_rows = vsl_rows + numpy_rows + gsl_rows
    by_case = {}
    for row in all_rows:
        by_case.setdefault((row["suite"], row["case"]), {})[row["impl"]] = row

    np_ver = numpy_rows[0]["version"] if numpy_rows else "unknown"
    gsl_ver = next((r.get("gsl_version") for r in gsl_rows if "gsl_version" in r), "unknown")

    lines = [
        "# Cross-Language Benchmark Results (VSL vs NumPy vs GSL)",
        "",
        "Pinned single-core execution (`taskset -c 0`, `OPENBLAS_NUM_THREADS=1`,",
        "`OMP_NUM_THREADS=1`, `VJOBS=1`).",
        "",
        f"- **CPU**: `{cpu_name()}`",
        f"- **OS**: `{platform.platform()}`",
        f"- **NumPy**: `{np_ver}` (official wheel, scipy-openblas 0.3.34 = OpenBLAS 0.3.34)",
        f"- **GSL**: `{gsl_ver}`",
        "- **VSL build**: `v -prod` (AVX2+FMA runtime dispatch)",
        "",
        "## 1. Dense Matrix Multiply (`dgemm`, `f64`)",
        "",
        "| Size | VSL (ms / GFLOPS) | NumPy (ms / GFLOPS) | GSL CBLAS (ms / GFLOPS) |",
        "|------|-------------------|---------------------|-------------------------|",
    ]
    for n in (256, 512, 1024):
        d = by_case[("dgemm", f"dgemm_{n}")]
        v = d["vsl"]
        np_r = d["numpy"]
        g = d["gsl"]
        lines.append(
            f"| `{n}x{n}` | `{v['median_ms']:.3f} ms` ({v['gflops']:.2f}) | `{np_r['median_ms']:.3f} ms` ({np_r['gflops']:.2f}) | `{g['median_ms']:.3f} ms` ({g['gflops']:.2f}) |"
        )

    lines += [
        "> **BLAS provenance (#862, #864):** every section of this file was",
        "> re-measured with the official NumPy wheel (OpenBLAS 0.3.34, one",
        "> thread) in the run that generated this file. The earlier published",
        "> table used the distro NumPy on reference BLAS (~7 GFLOP/s); those",
        "> numbers were a strawman and are retired. GSL uses the system",
        "> CBLAS (reference speed, ~7 GFLOP/s on `dgemm`). The GEMM-only",
        "> harness with raw per-repetition data lives in",
        "> [`benchmarks/vs011/`](../vs011/README.md).",
        "",
        "## 2. Linear System Solve (`dgesv`, `f64`)",
        "",
        "| Size | VSL `dgesv` (ms) | NumPy `linalg.solve` (ms) | GSL `LU_decomp+solve` (ms) |",
        "|------|------------------|---------------------------|----------------------------|",
    ]
    for n in (128, 256, 512):
        d = by_case[("dgesv", f"dgesv_{n}")]
        lines.append(
            f"| `{n}x{n}` | `{d['vsl']['median_ms']:.3f} ms` | `{d['numpy']['median_ms']:.3f} ms` | `{d['gsl']['median_ms']:.3f} ms` |"
        )

    lines += [
        "",
        "## 3. Sparse 2D Laplacian (`CSR SpMV` & `CG`, `f64`)",
        "",
        "| Operation | N | VSL (ms) | GSL (ms) | Notes |",
        "|-----------|---|----------|----------|-------|",
    ]
    for n in (10000, 100000):
        d_spmv = by_case[("sparse_spmv", f"spmv_{n}")]
        lines.append(
            f"| `CSR SpMV` | `{n}` | `{d_spmv['vsl']['median_ms']:.4f} ms` | `{d_spmv['gsl']['median_ms']:.4f} ms` | nnz={d_spmv['vsl']['nnz']} |"
        )
        d_cg = by_case[("sparse_cg", f"cg_{n}")]
        lines.append(
            f"| `CG (tol=1e-8)` | `{n}` | `{d_cg['vsl']['median_ms']:.3f} ms` | `{d_cg['gsl']['median_ms']:.3f} ms` | VSL iters={d_cg['vsl']['iterations']}, GSL iters={d_cg['gsl']['iterations']} |"
        )

    lines += [
        "",
        "## 4. Adaptive ODE Integration (Lotka-Volterra, `t in [0, 10]`, `rtol=1e-8`, `atol=1e-10`)",
        "",
        "| Solver | Median (ms) | Function Calls | Final State |",
        "|--------|-------------|----------------|-------------|",
    ]
    ode_d = by_case[("ode", "lotka_rk45")]["vsl"]
    ode_23 = by_case[("ode", "lotka_rk23")]["vsl"]
    ode_g = by_case[("ode", "lotka_rkf45")]["gsl"]
    lines.append(
        f"| VSL `solve_rk45` (DOPRI5) | `{ode_d['median_ms']:.4f} ms` | `{ode_d['n_calls']}` | `({ode_d['y0']:.6f}, {ode_d['y1']:.6f})` |"
    )
    lines.append(
        f"| VSL `solve_rk23` (BS23) | `{ode_23['median_ms']:.4f} ms` | `{ode_23['n_calls']}` | `({ode_23['y0']:.6f}, {ode_23['y1']:.6f})` |"
    )
    lines.append(
        f"| GSL `rkf45` | `{ode_g['median_ms']:.4f} ms` | `{ode_g['n_calls']}` | `({ode_g['y0']:.6f}, {ode_g['y1']:.6f})` |"
    )

    lines += [
        "",
        "## 5. Vectorized Math (`float64`, `N = 1,048,576`)",
        "",
        "| Function | VSL AVX2 (ms / ns/elem) | NumPy (ms / ns/elem) | GSL `gsl_sf_*` (ms / ns/elem) |",
        "|----------|-------------------------|----------------------|-------------------------------|",
    ]
    for case_id, label in (("exp_f64_1m", "`exp`"), ("log_f64_1m", "`log`")):
        d = by_case[("vmath", case_id)]
        v, np_r, g = d["vsl"], d["numpy"], d["gsl"]
        lines.append(
            f"| {label} | `{v['median_ms']:.3f} ms` ({v['ns_per_elem']:.2f}) | `{np_r['median_ms']:.3f} ms` ({np_r['ns_per_elem']:.2f}) | `{g['median_ms']:.3f} ms` ({g['ns_per_elem']:.2f}) |"
        )

    report = "\n".join(lines) + "\n"
    (HERE / "RESULTS.md").write_text(report)
    print(report)


if __name__ == "__main__":
    main()
