# Migrating from scikit-learn

This guide walks through the same shape of workflow a scikit-learn user expects:
fit a transformer on training rows only, fit an estimator, score it on the same
rows, and persist the fitted state for deployment. All values come from a
deterministic synthetic fixture, so results are reproducible.

## End-to-end example

```v
import vsl.ml
import vsl.metrics
import vsl.preprocessing

training := [[f64(1.0), 1.0], [2.0, 3.0], [3.0, 2.0], [4.0, 5.0]]
targets := [f64(3.0), 8.0, 7.0, 14.0]

mut scaler := preprocessing.StandardScaler.new()
scaled := scaler.fit_transform(training)!

mut data := ml.Data.from_raw_xy_sep(scaled, targets)!
mut model := ml.LinReg.new(mut data, 'migration')
model.train()

mut predictions := []f64{len: scaled.len}
for i, row in scaled {
	predictions[i] = model.predict(row)
}
println('MSE=${metrics.mean_squared_error(targets, predictions)!}')
println('R2=${metrics.r2_score(targets, predictions)!}')
```

Run the longer version, which also saves and reloads both artifacts:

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
| `LinearRegression` | `ml.LinReg` | `Data.from_raw_xy_sep` holds features and target |
| `Ridge`, `Lasso`, `ElasticNet` | `ml.Ridge`, `ml.Lasso`, `ml.ElasticNet` | Regularization parameters are explicit |
| `KNeighborsRegressor` | `ml.KNNRegressor` | Fixed-k only; radius queries are separate |
| `DecisionTreeClassifier` | `ml.DecisionTree` | Classification tree |
| `RandomForestClassifier` | `ml.RandomForest` | Deterministic with a seed |
| `GaussianNB`, `MultinomialNB` | `ml.GaussianNB`, `ml.MultinomialNB` | Smoothed probabilities |
| `AdaBoostClassifier` | `ml.AdaBoostClassifier` | Discrete AdaBoost with stumps |
| `mean_squared_error`, `r2_score` | `metrics.mean_squared_error`, `metrics.r2_score` | Same formulas |
| `joblib.dump` / `joblib.load` | `model.save_json` / `load_linear_artifact` | Versioned JSON artifacts, no code execution |

## Planned gaps

These are not implemented in VSL today. Track them with the linked issues
rather than assuming a drop-in replacement:

- SVR, gradient boosting, ExtraTrees, voting, and stacking —
  [#517](https://github.com/vlang/vsl/issues/517) and
  [#516](https://github.com/vlang/vsl/issues/516).
- DBSCAN, agglomerative clustering, Gaussian mixtures, and PCA beyond the
  available estimator — [#518](https://github.com/vlang/vsl/issues/518).
- Artifacts for transformers other than the two scalers —
  [#514](https://github.com/vlang/vsl/issues/514).
- ONNX export and cross-version artifact compatibility —
  [#580](https://github.com/vlang/vsl/issues/580).
- Leakage-safe RFE and sequential feature selection are available with
  caller-supplied scoring; see `preprocessing/README.md`.
