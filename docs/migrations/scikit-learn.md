# Migrating from scikit-learn

This guide walks through the same shape of workflow a scikit-learn user expects:
fit a transformer on training rows only, fit an estimator, score it on the same
rows, and persist the fitted state for deployment. All values come from a
deterministic synthetic fixture, so results are reproducible. The runnable
example uses `ml.LogReg`, the estimator with versioned JSON persistence on
`main`.

## End-to-end example

```v
import os
import vsl.ml
import vsl.metrics
import vsl.preprocessing

training := [[f64(1.0), 1.0], [2.0, 3.0], [3.0, 2.0], [4.0, 5.0], [5.0, 4.0], [6.0, 6.0]]
targets := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]

mut scaler := preprocessing.StandardScaler.new()
scaled := scaler.fit_transform(training)!

mut data := ml.Data.from_raw_xy_sep(scaled, targets)!
mut model := ml.LogReg.new(mut data, 'migration')
model.train(epochs: 1000, learning_rate: 0.1)

mut probabilities := []f64{len: scaled.len}
for i, row in scaled {
	probabilities[i] = model.predict(row)
}
println('log_loss=${metrics.log_loss(targets, probabilities)!}')

path := os.join_path(os.vtmp_dir(), 'vsl_migration_logreg.json')
model.save_json(path)!
artifact := ml.load_logreg_artifact(path)!
println('features=${artifact.n_features()}, p0=${artifact.predict(scaled[0])!}')
os.rm(path) or {}
```

Run the longer version, which also verifies that reloaded predictions match:

```sh
cd ~/.vmodules
v run ./vsl/examples/migration_sklearn/main.v
```

## Concept mapping

| scikit-learn | VSL | Notes |
| --- | --- | --- |
| `StandardScaler` | `preprocessing.StandardScaler` | `fit` then `transform`; `fit_transform` is available |
| `MinMaxScaler` | `preprocessing.MinMaxScaler` | Configurable output range |
| `SimpleImputer` | `preprocessing.SimpleImputer` | Policy variants for non-finite values |
| `OneHotEncoder` / `OrdinalEncoder` | `preprocessing.OneHotEncoder` / `OrdinalEncoder` | Unknown-category handling is explicit |
| `Pipeline` | `preprocessing.Pipeline` | Composes fitted transformers |
| `LogisticRegression` | `ml.LogReg` | `save_json` / `ml.load_logreg_artifact` persist fitted state |
| `LinearRegression` | `ml.LinReg` | `Data.from_raw_xy_sep` holds features and target |
| `Ridge`, `Lasso`, `ElasticNet` | `ml.Ridge`, `ml.Lasso`, `ml.ElasticNet` | Regularization parameters are explicit |
| `KNeighborsRegressor` | `ml.KNNRegressor` | Fixed-k only; radius queries are separate |
| `DecisionTreeClassifier` | `ml.DecisionTree` | Classification tree |
| `RandomForestClassifier` | `ml.RandomForest` | Deterministic with a seed |
| `GaussianNB`, `MultinomialNB` | `ml.GaussianNB`, `ml.MultinomialNB` | Smoothed probabilities |
| `log_loss`, `mean_squared_error`, `r2_score` | `metrics.log_loss`, `metrics.mean_squared_error`, `metrics.r2_score` | Same formulas |
| `joblib.dump` / `joblib.load` | `LogReg.save_json` / `ml.load_logreg_artifact` | Versioned JSON artifacts, no code execution |

## Planned / Tracking Issues

These capabilities are not on `main` yet. Track them with the linked PRs and
issues rather than assuming a drop-in replacement:

- `AdaBoostClassifier` and other probabilistic or ensemble estimators —
  [#516](https://github.com/vlang-science/vsl/issues/516).
- SVR, gradient boosting, ExtraTrees, voting, and stacking —
  [#517](https://github.com/vlang-science/vsl/issues/517).
- DBSCAN, agglomerative clustering, Gaussian mixtures, and PCA beyond the
  available estimator — [#518](https://github.com/vlang-science/vsl/issues/518).
- Artifact persistence for `LinReg` and other estimators —
  [#580](https://github.com/vlang-science/vsl/issues/580).
- Artifact persistence for transformers (`StandardScaler.save_json` /
  `preprocessing.load_scaler_artifact`) —
  [PR #710](https://github.com/vlang-science/vsl/pull/710).
- ONNX export and cross-version artifact compatibility —
  [#580](https://github.com/vlang-science/vsl/issues/580).
- Leakage-safe RFE and sequential feature selection are available with
  caller-supplied scoring; see `preprocessing/README.md`.
