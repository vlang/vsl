"""scikit-learn side of the matched estimator comparison (benchmarks/vs_sklearn/ml_bench.v).

Usage: sklearn_baseline.py [linreg|logreg|kmeans|pca|all]

The fixtures are generated with the same splitmix64 stream, draw order and formulas as
ml_bench.v. Thread counts are pinned to one through the environment (OPENBLAS_NUM_THREADS,
OMP_NUM_THREADS, MKL_NUM_THREADS) and threadpoolctl before any estimator runs. Missing
scikit-learn produces explicit ``skipped`` records, never numbers.
"""

from __future__ import annotations

import math
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from bench_records import Rng, emit, peak_rss_kib, skipped, stats_fields, timed  # noqa: E402

SEED = 20261130
SUITE = "ml"
WARMUPS = 2

CASES = {
    "linreg": "linreg_fit_2000x16",
    "logreg": "logreg_fit_2000x8",
    "kmeans": "kmeans_fit_5000x8_k5",
    "pca": "pca_fit_2000x16_c3",
}


def linreg_fixture():
    n, d = 2000, 16
    g = Rng(SEED)
    x = [[0.0] * d for _ in range(n)]
    y = [0.0] * n
    for i in range(n):
        v = 1.25
        for j in range(d):
            x[i][j] = g.uniform()
            v += x[i][j] * ((j % 5) - 2.0)
        y[i] = v + 0.1 * g.uniform()
    return x, y


def logreg_fixture():
    n, d = 2000, 8
    g = Rng(SEED)
    x = [[0.0] * d for _ in range(n)]
    y = [0.0] * n
    for i in range(n):
        z = -0.3
        for j in range(d):
            x[i][j] = g.uniform()
            z += x[i][j] * ((j % 3) - 1.0) * 1.5
        p = 1.0 / (1.0 + math.exp(-z))
        u = (g.uniform() + 1.0) / 2.0
        y[i] = 1.0 if u < p else 0.0
    return x, y


def kmeans_fixture():
    n, d, k = 5000, 8, 5
    g = Rng(SEED)
    x = [[0.0] * d for _ in range(n)]
    for i in range(n):
        b = i % k
        for j in range(d):
            x[i][j] = 8.0 * ((b * 3 + j * 5) % 7) - 24.0 + 0.5 * g.uniform()
    return x, k


def pca_fixture():
    n, d = 2000, 16
    g = Rng(SEED)
    scales = (3.0, 2.0, 1.0)
    x = [[0.0] * d for _ in range(n)]
    for i in range(n):
        z = [g.uniform() * scales[c] for c in range(3)]
        for j in range(d):
            v = 0.0
            for c in range(3):
                v += z[c] * (((j * (c + 2) + c) % 7) - 3.0) / 3.0
            x[i][j] = v + 0.1 * g.uniform()
    return x


def base(case_id: str, shape: str, reps: int, np, sklearn, op: str) -> dict:
    return {
        "suite": SUITE,
        "case": case_id,
        "impl": "scikit-learn",
        "status": "ok",
        "device": "cpu",
        "backend": "numpy-openblas/cython",
        "dtype": "f64",
        "shape": shape,
        "op": op,
        "threads": "1 (OPENBLAS_NUM_THREADS/OMP_NUM_THREADS/threadpoolctl pinned)",
        "warmups": WARMUPS,
        "repetitions": reps,
        "scikit_learn_version": sklearn.__version__,
        "numpy_version": np.__version__,
    }


def run_case(which: str, np, sklearn) -> None:
    case_id = CASES[which]
    if which == "linreg":
        from sklearn.linear_model import LinearRegression

        x, y = linreg_fixture()
        X, Y = np.array(x), np.array(y)
        model = LinearRegression().fit(X, Y)
        mse = float(np.mean((model.predict(X) - Y) ** 2))
        reps = 20
        samples = timed(lambda: LinearRegression().fit(X, Y), reps, WARMUPS)
        rec = base(case_id, "2000x16", reps, np, sklearn, "sklearn LinearRegression.fit")
        rec.update(stats_fields(samples))
        rec.update(
            metric_mse=mse,
            converged=1.0,
            check_coefficients=[float(model.intercept_)] + [float(v) for v in model.coef_],
        )
    elif which == "logreg":
        from sklearn.linear_model import LogisticRegression

        x, y = logreg_fixture()
        X, Y = np.array(x), np.array(y)

        def make():
            return LogisticRegression(
                C=np.inf, solver="newton-cholesky", tol=1e-12, max_iter=100
            )

        model = make().fit(X, Y)
        if int(model.n_iter_[0]) >= 100:
            emit({**base(case_id, "2000x8", 0, np, sklearn, "sklearn LogisticRegression"),
                  "status": "fail", "fail_reason": "newton-cholesky hit max_iter"})
            return
        p = model.predict_proba(X)[:, 1]
        logloss = float(-np.mean(np.where(Y == 1.0, np.log(p), np.log(1.0 - p))))
        accuracy = float(np.mean((p >= 0.5) == (Y == 1.0)))
        reps = 10
        samples = timed(lambda: make().fit(X, Y), reps, WARMUPS)
        rec = base(case_id, "2000x8", reps, np, sklearn,
                   "sklearn LogisticRegression(C=inf i.e. unpenalized, newton-cholesky)")
        rec.update(stats_fields(samples))
        rec.update(
            metric_accuracy=accuracy,
            metric_logloss=logloss,
            n_iter=int(model.n_iter_[0]),
            converged=1.0,
            check_coefficients=[float(model.intercept_[0])] + [float(v) for v in model.coef_[0]],
        )
    elif which == "kmeans":
        from sklearn.cluster import KMeans

        x, k = kmeans_fixture()
        X = np.array(x)
        init = X[::k][:k].copy()  # k points that all come from blob 0

        def make():
            return KMeans(n_clusters=k, init=init, n_init=1, algorithm="lloyd",
                          max_iter=300, tol=0.0)

        model = make().fit(X)
        if int(model.n_iter_) >= 300:
            emit({**base(case_id, "5000x8", 0, np, sklearn, "sklearn KMeans"),
                  "status": "fail", "fail_reason": "KMeans hit max_iter"})
            return
        reps = 10
        samples = timed(lambda: make().fit(X), reps, WARMUPS)
        rec = base(case_id, "5000x8", reps, np, sklearn,
                   "sklearn KMeans(init=array, n_init=1, lloyd, tol=0)")
        rec.update(stats_fields(samples))
        rec.update(
            metric_inertia=float(model.inertia_),
            n_iter=int(model.n_iter_),
            converged=1.0,
            check_inertia=[float(model.inertia_)],
        )
    else:
        from sklearn.decomposition import PCA

        X = np.array(pca_fixture())

        def make():
            return PCA(n_components=3, svd_solver="full")

        model = make().fit(X)
        reps = 5
        samples = timed(lambda: make().fit(X), reps, WARMUPS)
        rec = base(case_id, "2000x16", reps, np, sklearn, "sklearn PCA(svd_solver=full)")
        rec.update(stats_fields(samples))
        rec.update(
            metric_explained_variance_ratio_sum=float(model.explained_variance_ratio_.sum()),
            converged=1.0,
            check_explained_variance=[float(v) for v in model.explained_variance_],
            check_abs_components=[float(abs(v)) for row in model.components_ for v in row],
        )
    rec["peak_rss_kib"] = peak_rss_kib()
    emit(rec)


def main() -> int:
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    selected = list(CASES) if which == "all" else [which]
    if any(name not in CASES for name in selected):
        print(f"unknown case {which!r}; expected one of {sorted(CASES)} or all", file=sys.stderr)
        return 2
    try:
        import numpy as np
        import sklearn
        from threadpoolctl import threadpool_limits
    except ImportError as error:
        for name in selected:
            emit(skipped(SUITE, CASES[name], "scikit-learn", f"python dependency missing: {error}"))
        return 0
    with threadpool_limits(limits=1):
        for name in selected:
            run_case(name, np, sklearn)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
