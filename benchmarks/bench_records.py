"""Shared helpers for the VSL benchmark matrix: record emission, timing statistics.

Reference baselines (NumPy, SciPy, scikit-learn) print one ``VSLBENCH {json}`` line per
case, the same wire format the V benchmarks print through ``benchmarks/util/record.v``.
``run_matrix.py`` collects both sides and pairs them by ``(suite, case)``.
"""

from __future__ import annotations

import json
import math
import resource
import statistics
import sys
import time

PREFIX = "VSLBENCH "


def sanitize(value):
    """Replace non-finite floats with None so the output is strict JSON."""
    if isinstance(value, float) and not math.isfinite(value):
        return None
    if isinstance(value, (list, tuple)):
        return [sanitize(v) for v in value]
    if isinstance(value, dict):
        return {k: sanitize(v) for k, v in value.items()}
    return value


def emit(record: dict) -> None:
    print(PREFIX + json.dumps(sanitize(record), allow_nan=False), flush=True)


def skipped(suite: str, case: str, impl: str, reason: str) -> dict:
    return {"suite": suite, "case": case, "impl": impl, "status": "skipped", "skip_reason": reason}


def peak_rss_kib() -> float:
    return float(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)


def timed(body, repetitions: int, warmups: int) -> list[float]:
    """Run body warmups+repetitions times; return per-call milliseconds of the timed runs."""
    for _ in range(warmups):
        body()
    samples = []
    for _ in range(repetitions):
        started = time.perf_counter_ns()
        body()
        samples.append((time.perf_counter_ns() - started) / 1e6)
    return samples


def stats_fields(samples: list[float]) -> dict:
    ordered = sorted(samples)
    mean = sum(ordered) / len(ordered)
    return {
        "median_ms": statistics.median(ordered),
        "mean_ms": mean,
        "stddev_ms": math.sqrt(sum((s - mean) ** 2 for s in ordered) / len(ordered)),
        "min_ms": ordered[0],
        "max_ms": ordered[-1],
    }


class Rng:
    """splitmix64 stream, bit-identical to the V fixtures (``Rng`` in the V benchmarks)."""

    MASK = (1 << 64) - 1

    def __init__(self, seed: int):
        self.state = seed

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & self.MASK
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & self.MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & self.MASK
        return z ^ (z >> 31)

    def uniform(self) -> float:
        """Value in [-1, 1)."""
        return (self.next_u64() >> 11) / 9007199254740992.0 * 2.0 - 1.0


def fatal(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(2)
