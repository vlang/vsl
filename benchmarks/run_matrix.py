#!/usr/bin/env python3
"""VSL benchmark matrix aggregator (vlang-science/vsl#528, #529).

Builds the existing CPU benchmark suites and the CUDA, scikit-learn, GSL and SciPy
comparison programs with ``v -prod`` *before* any timing, runs the compiled binaries and the
Python/C reference baselines, pairs the results by case, verifies agreement, and writes one
machine-readable JSON file plus a Markdown table.

    python3 benchmarks/run_matrix.py --list
    python3 benchmarks/run_matrix.py --suite cuda --suite ml --quick \
        --json-out matrix.json --md-out matrix.md

Rules enforced here, not left to each benchmark:

* compile first (``-no-parallel -cc gcc -prod``), then execute the binary; compile time is never timed;
* a missing library, GPU or compiler produces an explicit ``skipped`` entry with a reason, never numbers;
* ratios are withheld for a case whose outputs disagree beyond the tolerance the benchmark declares;
* ratios are reported as measured (reference time / VSL time); nothing here ranks libraries.

The JSON layout (``schema_version`` 3) is a superset of the VTL matrix written by
``vtl/benchmarks/vs_numpy/check_matmul_perf.py`` (``schema_version`` 2): the same top-level
``environment`` and ``benchmarks[].{benchmark, unit, baseline, results[]}`` shape and the same
``<impl>_mean_ms`` / ``<ref>_over_<impl>`` naming (``vtl_mean_ms`` / ``numpy_over_vtl`` there).
``--merge a.json b.json`` concatenates the ``benchmarks`` of several files into one matrix.
"""

from __future__ import annotations

import argparse
import datetime
import json
import math
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

BENCH_DIR = Path(__file__).resolve().parent
SCHEMA_VERSION = 3
PREFIX = "VSLBENCH "
CORRECTNESS_FAIL_EXIT = 1


# --------------------------------------------------------------------------- parsing


def parse_records(text: str) -> list[dict]:
    """Collect every ``VSLBENCH {json}`` line."""
    records = []
    for line in text.splitlines():
        if line.startswith(PREFIX):
            try:
                records.append(json.loads(line[len(PREFIX):]))
            except json.JSONDecodeError:
                continue
    return records


_UNITS_TO_MS = {"ns": 1e-6, "μs": 1e-3, "us": 1e-3, "ms": 1.0, "s": 1e3}


def parse_time_ms(text: str) -> float | None:
    match = re.match(r"\s*([0-9.eE+-]+)\s*(ns|μs|us|ms|s)?\s*$", text)
    if not match:
        return None
    return float(match.group(1)) * _UNITS_TO_MS.get(match.group(2) or "ms", 1.0)


def _row(suite: str, case: str, impl: str, mean_ms: float, **extra) -> dict:
    record = {"suite": suite, "case": case, "impl": impl, "status": "ok", "mean_ms": mean_ms,
              "timing_statistic": "mean"}
    record.update(extra)
    return record


def parse_blas(text: str, impl: str = "vsl") -> list[dict]:
    """benchmarks/blas_bench.v: ``op | size | time | extra`` rows."""
    out = []
    for line in text.splitlines():
        parts = [p.strip() for p in line.split("|")]
        if len(parts) < 3 or parts[0] in ("Operation", "") or set(parts[0]) <= set("-+ "):
            continue
        ms = parse_time_ms(parts[2])
        if ms is None or not re.match(r"^[a-z0-9_]+$", parts[0]):
            continue
        extra = {}
        if len(parts) > 3 and parts[3].endswith("GFLOPS"):
            extra["gflops"] = float(parts[3].split()[0])
        if len(parts) > 3 and parts[3].startswith("checksum="):
            try:
                extra["checksum"] = float(parts[3].split("=", 1)[1])
            except ValueError:
                pass
        out.append(_row("blas", f"{parts[0]}_{parts[1]}", impl, ms, op=parts[0], shape=parts[1],
                        dtype="f64", device="cpu", **extra))
    return out


def parse_numpy_pipe(text: str, suite: str, v_names: dict[str, str]) -> tuple[list[dict], list[dict]]:
    """vs_numpy V rows (``gemm | 128x128 | ms | gflops``) and NumPy rows (``numpy gemm 128x128 | ms | ...``)."""
    v_rows, ref_rows = [], []
    for line in text.splitlines():
        parts = [p.strip() for p in line.split("|")]
        if len(parts) < 3:
            continue
        m = re.match(r"^numpy (\w+) (\S+)$", parts[0])
        if m:
            ms = parse_time_ms(parts[1])
            if ms is None:
                continue
            extra = {}
            for field_text in parts[2:]:
                if field_text.endswith("GFLOPS"):
                    extra["gflops"] = float(field_text.split()[0])
                if "checksum=" in field_text:
                    extra["checksum"] = float(field_text.split("checksum=")[1])
            ref_rows.append(_row(suite, f"{m.group(1)}_{m.group(2)}", "numpy", ms, op=m.group(1),
                                 shape=m.group(2), dtype="f64", device="cpu", **extra))
            continue
        if parts[0] in v_names and re.match(r"^\d+(x\d+)+$", parts[1]):
            try:
                ms = float(parts[2])
            except ValueError:
                continue
            extra = {}
            if len(parts) > 3:
                try:
                    extra["gflops"] = float(parts[3])
                except ValueError:
                    pass
            v_rows.append(_row(suite, f"{parts[0]}_{parts[1]}", "vsl", ms, op=parts[0],
                               shape=parts[1], dtype="f64", device="cpu", **extra))
    return v_rows, ref_rows


def parse_lapack(text: str, suite: str, impl: str) -> list[dict]:
    """``dgesv 64x64 | median 0.123 ms | checksum 1.0`` rows (V and SciPy share the layout)."""
    out = []
    for line in text.splitlines():
        m = re.match(r"^(\S+) (\d+x\d+) \| median ([0-9.eE+-]+) ms \| checksum ([0-9.eE+-]+)\s*$", line)
        if m:
            out.append({"suite": suite, "case": f"{m.group(1)}_{m.group(2)}", "impl": impl,
                        "status": "ok", "median_ms": float(m.group(3)), "timing_statistic": "median",
                        "checksum": float(m.group(4)), "op": m.group(1), "shape": m.group(2),
                        "dtype": "f64", "device": "cpu"})
    return out


def parse_fft(text: str, title_prefix: str, impl: str) -> list[dict]:
    """CSV table ``size,iterations,mean_us`` following the first title line that starts with title_prefix."""
    out, active = [], False
    for line in text.splitlines():
        if line.startswith(title_prefix):
            active = True
            continue
        if active and re.match(r"^\d+,\d+,[0-9.eE+-]+$", line):
            size, iterations, mean_us = line.split(",")
            out.append(_row("fft", f"rfft_f64_{size}", impl, float(mean_us) / 1000.0, op="rfft",
                            shape=size, dtype="f64", device="cpu", iterations=int(iterations)))
        elif active and line.strip() and not line.startswith("size,"):
            break
    return out


# ------------------------------------------------------------------------- pairing


def sanitize_name(name: str) -> str:
    return {"scikit-learn": "sklearn"}.get(name, re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_"))


def record_ms(record: dict) -> tuple[float | None, str | None]:
    for key, label in (("median_ms", "median"), ("mean_ms", "mean")):
        value = record.get(key)
        if isinstance(value, (int, float)) and math.isfinite(value) and value > 0:
            return float(value), label
    return None, None


def compare_checks(primary: dict, other: dict) -> tuple[float | None, str | None]:
    """Compare ``check_*`` vectors; returns (max abs error, failure reason or None).

    The tolerance comes from the primary record: ``|a - b| <= check_tol_abs + check_tol_rel * |b|``.
    """
    tol_abs = float(primary.get("check_tol_abs") or 0.0)
    tol_rel = float(primary.get("check_tol_rel") or 0.0)
    worst, reason, compared = 0.0, None, 0
    for key, value in primary.items():
        if not key.startswith("check_") or not isinstance(value, list) or key in ("check_tol_abs", "check_tol_rel"):
            continue
        reference = other.get(key)
        if not isinstance(reference, list):
            continue
        if len(reference) != len(value):
            return worst, f"{key}: length {len(value)} != {len(reference)}"
        for a, b in zip(value, reference):
            if a is None or b is None:
                return worst, f"{key}: non-finite value"
            compared += 1
            error = abs(a - b)
            worst = max(worst, error)
            if error > tol_abs + tol_rel * abs(b):
                reason = reason or f"{key}: |{a:.6g} - {b:.6g}| = {error:.3g} exceeds {tol_abs:g} + {tol_rel:g}*|ref|"
    if compared == 0:
        return None, None
    return worst, reason


def build_result(case: str, records: dict[str, dict], primary: str) -> dict:
    """Pair every implementation measured for one case into a single result entry."""
    base = records.get(primary)
    anchor = base or next(iter(records.values()))
    result: dict = {"case": case}
    for key in ("op", "dtype", "shape", "device", "backend"):
        if anchor.get(key) is not None:
            result[key] = anchor[key]
    result["primary"] = primary
    result["records"] = records
    result["skip_reason"] = None
    if base is None or base.get("status") == "skipped":
        result["status"] = "skipped"
        result["skip_reason"] = (base or {}).get("skip_reason", f"{primary} produced no result")
        result["correctness_status"] = "not_checked"
        return result
    if base.get("status") == "fail" or base.get("correctness_status") == "fail":
        result["status"] = "fail"
        result["correctness_status"] = "fail"
        result["fail_reason"] = base.get("fail_reason", "correctness validation failed")
        return result

    prefix = sanitize_name(primary)
    ms, statistic = record_ms(base)
    result[f"{prefix}_median_ms"] = base.get("median_ms")
    result[f"{prefix}_mean_ms"] = base.get("mean_ms")
    result[f"{prefix}_stddev_ms"] = base.get("stddev_ms")
    for extra in ("gflops", "checksum", "peak_rss_kib", "alloc_cold_ms", "alloc_pooled_ms", "h2d_ms",
                  "warmup_first_launch_ms", "d2h_ms", "resident_total_ms", "end_to_end_ms"):
        if extra in base:
            result[f"{prefix}_{extra}"] = base[extra]
    result["ratio_statistic"] = statistic
    result["ratio_definition"] = (f"<reference time> / {primary} time, same statistic; > 1 means the reference took longer in this measurement."
                                  + (" The plain ratio uses kernel-only time; *_resident_total adds H2D+D2H and *_end_to_end uses the pooled public API call."
                                     if "end_to_end_ms" in base else ""))

    status, correctness, failures, skipped_refs = "pass", "not_checked", [], []
    worst = None
    for name, record in records.items():
        if name == primary:
            continue
        key = sanitize_name(name)
        if record.get("status") == "skipped":
            skipped_refs.append({"impl": name, "reason": record.get("skip_reason", "skipped")})
            continue
        if record.get("status") == "fail" or record.get("correctness_status") == "fail":
            failures.append(f"{name}: {record.get('fail_reason', 'failed its own validation')}")
            continue
        for extra in ("median_ms", "mean_ms", "stddev_ms", "gflops", "checksum", "peak_rss_kib"):
            if extra in record:
                result[f"{key}_{extra}"] = record[extra]
        error, reason = compare_checks(base, record)
        if error is not None:
            correctness = "fail" if reason else (correctness if correctness == "fail" else "pass")
            worst = error if worst is None else max(worst, error)
            if reason:
                failures.append(f"{name}: {reason}")
                result[f"{key}_over_{prefix}"] = None
                continue
        other_ms, other_stat = record_ms(record)
        if other_ms and other_stat == "median":
            # GPU records also report transfer-inclusive totals; ratios against them keep
            # the kernel-only ratio from being read as an end-to-end result.
            for variant in ("resident_total", "end_to_end"):
                total = base.get(f"{variant}_ms")
                if isinstance(total, (int, float)) and total > 0:
                    result[f"{key}_over_{prefix}_{variant}"] = other_ms / total
        if ms and other_ms:
            if other_stat != statistic:
                a = base.get("mean_ms") if other_stat == "mean" else base.get("median_ms")
                ratio_base = a if isinstance(a, (int, float)) and a > 0 else ms
                result[f"{key}_over_{prefix}"] = other_ms / ratio_base
                result[f"{key}_ratio_statistic"] = other_stat
            else:
                result[f"{key}_over_{prefix}"] = other_ms / ms
    if worst is not None:
        result["max_abs_error"] = worst
    if base.get("correctness_status") == "pass" and correctness == "not_checked":
        correctness = "pass"
    if failures:
        status, correctness = "fail", "fail"
        result["fail_reason"] = "; ".join(failures)
        for key in [k for k in result if "_over_" in k]:
            result[key] = None  # never report a ratio for outputs that disagree
    result["status"] = status
    result["correctness_status"] = correctness
    if skipped_refs:
        result["skipped_references"] = skipped_refs
    return result


def aggregate(records: list[dict], primary_by_suite: dict[str, str]) -> dict[str, list[dict]]:
    """Group records by suite and case, then pair them."""
    suites: dict[str, dict[str, dict[str, dict]]] = {}
    for record in records:
        suites.setdefault(record["suite"], {}).setdefault(record["case"], {})[record["impl"]] = record
    return {
        suite: [build_result(case, impls, primary_by_suite.get(suite, "vsl")) for case, impls in cases.items()]
        for suite, cases in suites.items()
    }


# ----------------------------------------------------------------------- environment


def run_text(command: list[str], timeout: float = 20.0) -> str | None:
    try:
        completed = subprocess.run(command, capture_output=True, text=True, timeout=timeout, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return completed.stdout.strip() if completed.returncode == 0 else None


def cpu_model() -> str | None:
    try:
        for line in Path("/proc/cpuinfo").read_text().splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return platform.processor() or None


def detect_gpu() -> dict:
    """Describe the NVIDIA GPU, or return {'available': False, 'reason': ...}."""
    smi = shutil.which("nvidia-smi")
    if smi is None:
        return {"available": False, "reason": "nvidia-smi not found"}
    out = run_text([smi, "--query-gpu=name,driver_version,memory.total", "--format=csv,noheader"])
    if not out:
        return {"available": False, "reason": "nvidia-smi reported no usable device"}
    name, driver, memory = [part.strip() for part in out.splitlines()[0].split(",")]
    nvcc = shutil.which("nvcc") or ("/opt/cuda/bin/nvcc" if Path("/opt/cuda/bin/nvcc").exists() else None)
    release = run_text([nvcc, "--version"]) if nvcc else None
    nvcc_release = re.search(r"release ([0-9.]+)", release or "")
    headers = any(Path(p, "cuda_runtime.h").exists() for p in ("/opt/cuda/include", "/usr/local/cuda/include"))
    return {"available": True, "name": name, "driver_version": driver, "memory_total": memory,
            "nvcc_release": nvcc_release.group(1) if nvcc_release else None, "cuda_headers": headers}


def gsl_info() -> dict:
    version = run_text(["pkg-config", "--modversion", "gsl"])
    if version is None:
        return {"available": False, "reason": "pkg-config could not find gsl (install libgsl development files)"}
    return {"available": True, "version": version,
            "cflags": run_text(["pkg-config", "--cflags", "gsl"]) or "",
            "libs": run_text(["pkg-config", "--libs", "gsl"]) or "-lgsl -lgslcblas"}


def environment_metadata(args, v_cmd: list[str], threads: int) -> dict:
    return {
        "os": platform.platform(),
        "machine": platform.machine(),
        "processor": cpu_model(),
        "logical_cpu_count": os.cpu_count(),
        "python_version": platform.python_version(),
        "v_version": run_text(v_cmd + ["version"]),
        "c_compiler": (run_text(["gcc", "--version"]) or "").splitlines()[0] if shutil.which("gcc") else None,
        "v_flags": "-no-parallel -cc gcc -prod" + (" -cflags -march=native" if args.march_native else ""),
        "march_native": bool(args.march_native),
        "threads": threads,
        "openblas_num_threads": str(threads),
        "omp_num_threads": str(threads),
        "gpu": detect_gpu(),
        "gsl": gsl_info(),
        "numpy_version": None,
        "scipy_version": None,
        "sklearn_version": None,
        "quick": bool(args.quick),
    }


# -------------------------------------------------------------------------- execution


@dataclass
class Runner:
    v_cmd: list[str]
    v_src_root: str
    build_dir: Path
    python: str
    threads: int
    march_native: bool
    quick: bool
    builds: list[dict] = field(default_factory=list)

    def env(self) -> dict:
        env = dict(os.environ)
        for key in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS", "VECLIB_MAXIMUM_THREADS"):
            env[key] = str(self.threads)
        if self.quick:
            env["VSL_BENCH_QUICK"] = "1"
        return env

    def compile_v(self, suite: str, source: str, flags: list[str]) -> Path | None:
        name = re.sub(r"[^A-Za-z0-9]+", "_", f"{suite}_{Path(source).stem}")
        out = self.build_dir / name
        command = self.v_cmd + ["-no-parallel", "-cc", "gcc", "-prod"]
        if self.march_native:
            command += ["-cflags", "-march=native"]
        command += flags + ["-o", str(out), f"{self.v_src_root.rstrip('/')}/{source}"]
        started = time.monotonic()
        completed = subprocess.run(command, capture_output=True, text=True, env=self.env(), check=False)
        entry = {"suite": suite, "source": source, "command": " ".join(shlex.quote(c) for c in command),
                 "compile_seconds": round(time.monotonic() - started, 1),
                 "status": "ok" if completed.returncode == 0 and out.exists() else "fail"}
        if entry["status"] == "fail":
            tail = [l for l in (completed.stdout + completed.stderr).splitlines() if "error" in l.lower()]
            entry["error"] = (tail[0] if tail else (completed.stderr or completed.stdout).strip()[-300:])[:300]
        self.builds.append(entry)
        return out if entry["status"] == "ok" else None

    def compile_c(self, suite: str, source: str, gsl: dict) -> Path | None:
        out = self.build_dir / re.sub(r"[^A-Za-z0-9]+", "_", f"{suite}_{Path(source).stem}")
        command = ["gcc", "-O3", "-o", str(out), str(BENCH_DIR / source)] + shlex.split(gsl["cflags"]) \
            + shlex.split(gsl["libs"]) + ["-lm"]
        started = time.monotonic()
        completed = subprocess.run(command, capture_output=True, text=True, check=False)
        entry = {"suite": suite, "source": source, "command": " ".join(shlex.quote(c) for c in command),
                 "compile_seconds": round(time.monotonic() - started, 1),
                 "status": "ok" if completed.returncode == 0 else "fail"}
        if entry["status"] == "fail":
            entry["error"] = completed.stderr.strip()[-300:]
        self.builds.append(entry)
        return out if entry["status"] == "ok" else None

    def run(self, command: list[str], cwd: Path | None = None) -> tuple[str, str | None]:
        """Run a compiled binary or baseline; returns (stdout, failure reason or None)."""
        try:
            completed = subprocess.run(command, capture_output=True, text=True, env=self.env(),
                                       cwd=cwd, check=False, timeout=1800)
        except subprocess.TimeoutExpired:
            return "", "timed out after 1800 s"
        if completed.returncode != 0:
            stderr = completed.stderr.strip().splitlines()
            missing = [l for l in stderr if "No module named" in l or "ModuleNotFoundError" in l]
            reason = missing[-1] if missing else (stderr[-1] if stderr else f"exit status {completed.returncode}")
            if missing:
                reason = f"python dependency missing: {reason}"
            return completed.stdout, reason[:300]
        return completed.stdout, None


def skipped_case(suite: str, case: str, impl: str, reason: str) -> dict:
    return {"suite": suite, "case": case, "impl": impl, "status": "skipped", "skip_reason": reason}


# --------------------------------------------------------------------------- suites


@dataclass
class Suite:
    name: str
    title: str
    primary: str
    description: str
    collect: Callable[[Runner, dict], list[dict]]
    baselines: list[str] = field(default_factory=list)


def baseline_python(runner: Runner, script: str, *script_args: str) -> tuple[str, str | None]:
    return runner.run([runner.python, str(BENCH_DIR / script), *script_args], cwd=BENCH_DIR)


def collect_blas(runner: Runner, ctx: dict) -> list[dict]:
    binary = runner.compile_v("blas", "blas_bench.v", [])
    if binary is None:
        return [skipped_case("blas", "all", "vsl", "benchmark failed to compile; see builds")]
    text, failure = runner.run([str(binary)])
    return parse_blas(text) if failure is None else [skipped_case("blas", "all", "vsl", failure)]


def make_numpy_suite(suite: str, source: str, baseline_arg: str, v_names: dict[str, str]):
    def collect(runner: Runner, ctx: dict) -> list[dict]:
        binary = runner.compile_v(suite, source, [])
        records: list[dict] = []
        if binary is None:
            return [skipped_case(suite, "all", "vsl", "benchmark failed to compile; see builds")]
        text, failure = runner.run([str(binary)])
        if failure:
            return [skipped_case(suite, "all", "vsl", failure)]
        v_rows, _ = parse_numpy_pipe(text, suite, v_names)
        records += v_rows
        base_text, base_failure = baseline_python(runner, "vs_numpy/numpy_baseline.py", baseline_arg)
        if base_failure:
            records += [skipped_case(suite, r["case"], "numpy", base_failure) for r in v_rows]
        else:
            _, ref_rows = parse_numpy_pipe(base_text, suite, v_names)
            records += ref_rows
        return records
    return collect


def collect_lapack(runner: Runner, ctx: dict) -> list[dict]:
    suite = "lapack"
    binary = runner.compile_v(suite, "vs_scipy/lapack_bench.v", [])
    if binary is None:
        return [skipped_case(suite, "all", "vsl", "benchmark failed to compile; see builds")]
    text, failure = runner.run([str(binary)])
    if failure:
        return [skipped_case(suite, "all", "vsl", failure)]
    v_rows = parse_lapack(text, suite, "vsl")
    base_text, base_failure = baseline_python(runner, "vs_scipy/scipy_lapack_baseline.py")
    if base_failure:
        return v_rows + [skipped_case(suite, r["case"], "scipy", base_failure) for r in v_rows]
    return v_rows + parse_lapack(base_text, suite, "scipy")


def collect_fft(runner: Runner, ctx: dict) -> list[dict]:
    binary = runner.compile_v("fft", "fft_bench.v", [])
    if binary is None:
        return [skipped_case("fft", "all", "vsl", "benchmark failed to compile; see builds")]
    text, failure = runner.run([str(binary)])
    if failure:
        return [skipped_case("fft", "all", "vsl", failure)]
    v_rows = parse_fft(text, "VSL PocketFFT real f64", "vsl")
    base_text, base_failure = baseline_python(runner, "fft_numpy_baseline.py")
    if base_failure:
        return v_rows + [skipped_case("fft", r["case"], "numpy", base_failure) for r in v_rows]
    return v_rows + parse_fft(base_text, "NumPy real f64 rfft", "numpy")


def cuda_gate(gpu: dict) -> str | None:
    if not gpu.get("available"):
        return f"no usable NVIDIA GPU: {gpu.get('reason', 'unknown')}"
    if not gpu.get("cuda_headers"):
        return "CUDA toolkit headers (cuda_runtime.h) not found under /opt/cuda or /usr/local/cuda"
    return None


def collect_cuda(runner: Runner, ctx: dict) -> list[dict]:
    reason = cuda_gate(ctx["gpu"])
    if reason:
        return [skipped_case("cuda", "all", "vsl-cuda", reason)]
    binary = runner.compile_v("cuda", "cuda_matrix_bench.v", ["-d", "cuda"])
    if binary is None:
        return [skipped_case("cuda", "all", "vsl-cuda", "CUDA benchmark failed to compile; see builds")]
    text, failure = runner.run([str(binary)])
    records = parse_records(text)
    if failure and not records:
        return [skipped_case("cuda", "all", "vsl-cuda", f"CUDA benchmark failed: {failure}")]
    base_text, base_failure = baseline_python(runner, "vs_numpy/cuda_baseline.py", *(["--quick"] if runner.quick else []))
    if base_failure:
        records += [skipped_case("cuda", r["case"], "numpy", base_failure) for r in records if r["impl"] == "vsl-cuda"]
    else:
        records += parse_records(base_text)
    return records


ML_CASES = ["linreg", "logreg", "kmeans", "pca"]


def collect_ml(runner: Runner, ctx: dict) -> list[dict]:
    suite = "ml"
    binary = runner.compile_v(suite, "vs_sklearn/ml_bench.v", [])
    if binary is None:
        return [skipped_case(suite, "all", "vsl", "benchmark failed to compile; see builds")]
    records: list[dict] = []
    for case in ML_CASES:
        text, failure = runner.run([str(binary), case])
        records += parse_records(text) or [skipped_case(suite, case, "vsl", failure or "no output")]
        base_text, base_failure = baseline_python(runner, "vs_sklearn/sklearn_baseline.py", case)
        base = parse_records(base_text)
        records += base or [skipped_case(suite, case, "scikit-learn", base_failure or "no output")]
    return records


def collect_gsl_pair(suite: str, v_source: str, c_source: str, py_arg: str, label: str):
    def collect(runner: Runner, ctx: dict) -> list[dict]:
        binary = runner.compile_v(suite, v_source, [])
        if binary is None:
            return [skipped_case(suite, "all", "vsl", "benchmark failed to compile; see builds")]
        text, failure = runner.run([str(binary)])
        records = parse_records(text)
        if failure and not records:
            return [skipped_case(suite, "all", "vsl", failure)]
        base_text, base_failure = baseline_python(runner, "vs_gsl/scipy_baseline.py", py_arg)
        base = parse_records(base_text)
        records += base or [skipped_case(suite, r["case"], "scipy", base_failure or "no output")
                            for r in records if r["impl"] == "vsl"]
        gsl = ctx["gsl"]
        if not gsl.get("available"):
            records += [skipped_case(suite, r["case"], "gsl", gsl["reason"]) for r in records if r["impl"] == "vsl"]
            return records
        gsl_binary = runner.compile_c(suite, c_source, gsl)
        if gsl_binary is None:
            records += [skipped_case(suite, r["case"], "gsl", f"{c_source} failed to compile; see builds")
                        for r in records if r["impl"] == "vsl"]
            return records
        gsl_text, gsl_failure = runner.run([str(gsl_binary)])
        records += parse_records(gsl_text) or [skipped_case(suite, "all", "gsl", gsl_failure or "no output")]
        return records
    return collect


SUITES: dict[str, Suite] = {s.name: s for s in [
    Suite("blas", "BLAS (levels 1-3)", "vsl", "benchmarks/blas_bench.v; VSL only, no matched reference", collect_blas),
    Suite("matmul", "GEMM vs NumPy", "vsl", "benchmarks/vs_numpy/matmul_bench.v + numpy_baseline.py matmul",
          make_numpy_suite("matmul", "vs_numpy/matmul_bench.v", "matmul", {"gemm": "gemm"}), ["numpy"]),
    Suite("gemv", "GEMV vs NumPy", "vsl", "benchmarks/vs_numpy/gemv_bench.v + numpy_baseline.py gemv",
          make_numpy_suite("gemv", "vs_numpy/gemv_bench.v", "gemv", {"gemv": "gemv"}), ["numpy"]),
    Suite("conv2d", "Conv2D vs NumPy", "vsl", "benchmarks/vs_numpy/conv2d_bench.v + numpy_baseline.py conv2d",
          make_numpy_suite("conv2d", "vs_numpy/conv2d_bench.v", "conv2d", {"conv2d": "conv2d"}), ["numpy"]),
    Suite("lapack", "LAPACK vs SciPy", "vsl", "benchmarks/vs_scipy/lapack_bench.v + scipy_lapack_baseline.py",
          collect_lapack, ["scipy"]),
    Suite("fft", "Real FFT vs NumPy", "vsl", "benchmarks/fft_bench.v + fft_numpy_baseline.py", collect_fft, ["numpy"]),
    Suite("cuda", "CUDA variants (#528)", "vsl-cuda",
          "benchmarks/cuda_matrix_bench.v (-d cuda) + vs_numpy/cuda_baseline.py; also reports the VSL CPU backend",
          collect_cuda, ["numpy", "vsl-cpu"]),
    Suite("ml", "Estimators vs scikit-learn (#529)", "vsl",
          "benchmarks/vs_sklearn/ml_bench.v + sklearn_baseline.py", collect_ml, ["scikit-learn"]),
    Suite("special", "Special functions vs GSL and SciPy (#529)", "vsl",
          "benchmarks/vs_gsl/special_bench.v + gsl_special_bench.c + scipy_baseline.py special",
          collect_gsl_pair("special", "vs_gsl/special_bench.v", "vs_gsl/gsl_special_bench.c", "special", "special"),
          ["scipy", "gsl"]),
    Suite("ode", "ODE solvers vs GSL and SciPy (#529)", "vsl",
          "benchmarks/vs_gsl/ode_bench.v + gsl_ode_bench.c + scipy_baseline.py ode",
          collect_gsl_pair("ode", "vs_gsl/ode_bench.v", "vs_gsl/gsl_ode_bench.c", "ode", "ode"), ["scipy", "gsl"]),
]}
# vsl-cpu only exists as a companion record in the cuda suite.
DEFAULT_SUITES = list(SUITES)


# --------------------------------------------------------------------------- reporting


def fmt_ms(value) -> str:
    if not isinstance(value, (int, float)):
        return "n/a"
    return f"{value:.4g}"


def result_row(result: dict) -> str:
    primary = sanitize_name(result["primary"])
    ms = result.get(f"{primary}_median_ms") or result.get(f"{primary}_mean_ms")
    refs = []
    grouped: dict[str, list[str]] = {}
    for key, value in result.items():
        if f"_over_{primary}" not in key or key.endswith("_ratio_statistic"):
            continue
        name, _, variant = key.partition(f"_over_{primary}")
        kernel_only = result.get(f"{primary}_end_to_end_ms") is not None
        label = variant.lstrip("_").replace("_", "-") or ("kernel-only" if kernel_only else "")
        text = f"{value:.3g}x" if isinstance(value, (int, float)) else "withheld"
        grouped.setdefault(name, []).append(f"{label} {text}".strip())
    for name, ratios in grouped.items():
        ref_ms = result.get(f"{name}_median_ms") or result.get(f"{name}_mean_ms")
        refs.append(f"{name} {fmt_ms(ref_ms)} ms ({', '.join(ratios)})")
    for skipped in result.get("skipped_references", []):
        refs.append(f"{skipped['impl']} skipped")
    note = result.get("skip_reason") or result.get("fail_reason") or ""
    return "| {case} | {shape} | {status} | {ms} | {refs} | {note} |".format(
        case=result["case"], shape=result.get("shape", ""), status=result["status"],
        ms=fmt_ms(ms) if ms else "", refs="; ".join(refs), note=note.replace("|", "/")[:160])


def render_markdown(payload: dict) -> str:
    env = payload["environment"]
    gpu = env.get("gpu", {})
    lines = [
        "# VSL benchmark matrix",
        "",
        f"Generated {payload['generated_at']} by `benchmarks/run_matrix.py` (schema {payload['schema_version']}).",
        "",
        f"- Host: {env.get('processor')} ({env.get('logical_cpu_count')} logical CPUs), {env.get('os')}",
        f"- V: {env.get('v_version')}; flags `{env.get('v_flags')}`; C compiler: {env.get('c_compiler')}",
        f"- Reference threads: {env.get('threads')} (OPENBLAS/OMP/MKL pinned); VSL CPU paths measured are single-threaded",
        f"- Python {env.get('python_version')}, NumPy {env.get('numpy_version')}, SciPy {env.get('scipy_version')},"
        f" scikit-learn {env.get('sklearn_version')}, GSL {env.get('gsl', {}).get('version')}",
    ]
    if gpu.get("available"):
        lines.append(f"- GPU: {gpu.get('name')}, driver {gpu.get('driver_version')}, memory {gpu.get('memory_total')}, nvcc {gpu.get('nvcc_release')}")
    else:
        lines.append(f"- GPU: unavailable ({gpu.get('reason')})")
    lines += [
        "",
        "Ratios are `reference time / VSL time` for the same statistic as measured on this host; a value above 1",
        "means the reference took longer in that one measurement. They describe these workloads only and do not rank libraries.",
        "",
    ]
    for bench in payload["benchmarks"]:
        lines += [f"## {bench['title']}", "", f"{bench['description']}", "",
                  "| case | shape | status | VSL ms | references | note |", "| --- | --- | --- | ---: | --- | --- |"]
        lines += [result_row(r) for r in bench["results"]]
        lines.append("")
        for r in bench["results"]:
            detail = r.get("records", {}).get("vsl-cuda")
            if detail and detail.get("status") == "ok":
                lines.append(
                    f"- `{r['case']}` phases (ms): alloc cold {fmt_ms(detail.get('alloc_cold_ms'))}, pooled {fmt_ms(detail.get('alloc_pooled_ms'))}; "
                    f"H2D {fmt_ms(detail.get('h2d_ms'))}; first-launch warm-up {fmt_ms(detail.get('warmup_first_launch_ms'))}; "
                    f"kernel {fmt_ms(detail.get('median_ms'))}; D2H {fmt_ms(detail.get('d2h_ms'))}; "
                    f"pooled end-to-end API {fmt_ms(detail.get('end_to_end_ms'))}; {detail.get('precision')}; "
                    f"CUDA {detail.get('cuda_runtime_version')}, driver supports {detail.get('cuda_driver_version_supported')}, "
                    f"cuBLAS {detail.get('cublas_version')}, cuDNN {detail.get('cudnn_version')}; max |error| {detail.get('max_abs_error'):.3g}")
        lines.append("")
    if payload.get("builds"):
        lines += ["## Builds", "", "| suite | source | status | compile s |", "| --- | --- | --- | ---: |"]
        lines += [f"| {b['suite']} | {b['source']} | {b['status']}{(': ' + b['error']) if b.get('error') else ''} | {b['compile_seconds']} |"
                  for b in payload["builds"]]
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def collect_versions(env: dict, records: list[dict]) -> None:
    for record in records:
        for key, target in (("numpy_version", "numpy_version"), ("scipy_version", "scipy_version"),
                            ("scikit_learn_version", "sklearn_version")):
            if record.get(key) and not env.get(target):
                env[target] = record[key]


def merge_files(paths: list[str]) -> dict:
    merged = None
    for path in paths:
        payload = json.loads(Path(path).read_text(encoding="utf-8"))
        library = payload.get("library", "unknown")
        for bench in payload.get("benchmarks", []):
            bench.setdefault("library", library)
        if merged is None:
            merged = {"schema_version": SCHEMA_VERSION, "library": "merged", "generated_at": payload.get("generated_at"),
                      "environments": {}, "benchmarks": []}
        merged["environments"][library] = payload.get("environment")
        merged["benchmarks"] += payload.get("benchmarks", [])
    return merged or {}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--suite", action="append", choices=DEFAULT_SUITES + ["all"], help="suite to run (repeatable; default all)")
    parser.add_argument("--list", action="store_true", help="list suites and exit")
    parser.add_argument("--quick", action="store_true", help="smaller CUDA sizes (sets VSL_BENCH_QUICK=1)")
    parser.add_argument("--json-out", type=Path, help="write the JSON matrix here")
    parser.add_argument("--md-out", type=Path, help="write the Markdown table here")
    parser.add_argument("--v-cmd", default=os.environ.get("VSL_BENCH_V", "v"), help="command prefix that runs V (default $VSL_BENCH_V or v)")
    parser.add_argument("--v-src-root", default=os.environ.get("VSL_BENCH_V_SRC", str(BENCH_DIR)),
                        help="directory V uses to find benchmark sources (default: this directory)")
    parser.add_argument("--build-dir", type=Path, help="directory for compiled binaries (default: temporary)")
    parser.add_argument("--python", default=sys.executable, help="Python used for baselines")
    parser.add_argument("--threads", type=int, default=1, help="thread count pinned for reference libraries")
    parser.add_argument("--march-native", action="store_true", help="add -cflags -march=native (local runs only)")
    parser.add_argument("--merge", nargs="+", metavar="JSON", help="merge matrices (e.g. VSL and VTL) into --json-out and exit")
    parser.add_argument("--no-fail-on-mismatch", action="store_true", help="exit 0 even when outputs disagree")
    args = parser.parse_args(argv)

    if args.list:
        for suite in SUITES.values():
            print(f"{suite.name:8} {suite.title}: {suite.description}")
        return 0
    if args.merge:
        if not args.json_out:
            parser.error("--merge requires --json-out")
        args.json_out.write_text(json.dumps(merge_files(args.merge), indent=2, allow_nan=False) + "\n", encoding="utf-8")
        return 0

    selected = DEFAULT_SUITES if not args.suite or "all" in args.suite else args.suite
    v_cmd = shlex.split(args.v_cmd)
    build_dir = args.build_dir or Path(tempfile.mkdtemp(prefix="vsl-bench-"))
    build_dir.mkdir(parents=True, exist_ok=True)
    env = environment_metadata(args, v_cmd, args.threads)
    runner = Runner(v_cmd, args.v_src_root, build_dir, args.python, args.threads, args.march_native, args.quick)
    ctx = {"gpu": env["gpu"], "gsl": env["gsl"]}

    benchmarks, all_records, exit_code = [], [], 0
    for name in selected:
        suite = SUITES[name]
        print(f"== {name}: {suite.title}", file=sys.stderr, flush=True)
        records = suite.collect(runner, ctx)
        all_records += records
        results = aggregate(records, {name: suite.primary}).get(name, [])
        # A suite-level skip ("all") must not hide behind per-case entries.
        results.sort(key=lambda r: r["case"])
        benchmarks.append({"benchmark": name, "title": suite.title, "description": suite.description,
                           "unit": "ms", "baseline": suite.baselines, "results": results})
        if any(r["status"] == "fail" for r in results):
            exit_code = CORRECTNESS_FAIL_EXIT
    collect_versions(env, all_records)
    payload = {"schema_version": SCHEMA_VERSION, "library": "vsl",
               "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
               "environment": env, "builds": runner.builds, "benchmarks": benchmarks}
    if args.json_out:
        args.json_out.write_text(json.dumps(payload, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    markdown = render_markdown(payload)
    if args.md_out:
        args.md_out.write_text(markdown, encoding="utf-8")
    else:
        print(markdown)
    if args.build_dir is None:
        shutil.rmtree(build_dir, ignore_errors=True)
    return 0 if args.no_fail_on_mismatch else exit_code


if __name__ == "__main__":
    raise SystemExit(main())
