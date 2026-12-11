# VSL Machine Learning (vsl.ml)

VSL aims to provide a robust set of tools for scientific computing with an emphasis
on performance and ease of use. In the `vsl.ml` module, some machine learning
models are designed as observers of data, meaning they re-train automatically when
data changes, while others do not require this functionality.

## Key Features

- **Observers of Data**: Some machine learning models in VSL act as observers,
  re-training automatically when data changes.
- **High Performance**: Leverages V’s performance optimizations and can integrate
  with C and Fortran libraries like Open BLAS and LAPACK.
- **Versatile Algorithms**: Supports a variety of machine learning algorithms and
  models.

## Usage

### Loading Data

The `Data` struct in `vsl.ml` is designed to hold data in matrix format for machine
learning tasks. Here's a brief overview of how to use it:

#### Creating a Data Object

You can create a `Data` object using the following methods:

- `Data.new`: Creates a new `Data` object with specified dimensions.
- `Data.from_raw_x`: Creates a `Data` object from raw x values (without y values).
- `Data.from_raw_xy`: Creates a `Data` object from raw x and y values combined in a single matrix.
- `Data.from_raw_xy_sep`: Creates a `Data` object from separate x and y raw values.

### Data Methods

The `Data` struct has several key methods to manage and manipulate data:

- `set(x, y)`: Sets the x matrix and y vector and notifies observers.
- `set_y(y)`: Sets the y vector and notifies observers.
- `set_x(x)`: Sets the x matrix and notifies observers.
- `split(ratio)`: Splits the data into two parts based on the given ratio.
- `clone()`: Returns a deep copy of the Data object without observers.
- `clone_with_same_x()`: Returns a deep copy of the Data object but shares the same x reference.
- `add_observer(obs)`: Adds an observer to the data object.
- `notify_update()`: Notifies observers of data changes.

### Stat Observer

The `Stat` struct is an observer of `Data`, providing statistical analysis of the
data it observes. It automatically updates its statistics when the underlying data
changes.

## Observer Models

The following machine learning models in VSL are compatible with the `Observer`
pattern. This means they can observe data changes and automatically update
themselves.

### K-Means Clustering

K-Means Clustering is used for unsupervised learning to group data points into
clusters. As an observer model, it re-trains automatically when the data changes,
which is useful for dynamic datasets that require continuous updates.

### K-Nearest Neighbors (KNN)

K-Nearest Neighbors (KNN) is used for classification tasks where the target
variable is categorical. As an observer model, it re-trains automatically when the
data changes, which is beneficial for datasets that are frequently updated.

### Exact Neighbor Queries

`query_neighbors(training, queries, k, metric)` returns each query row's top-k
training-row indices and distances, ordered by distance and then by original
training index. Euclidean and Manhattan metrics are supported; identical rows
remain distinct neighbors. `KNNRegressor` uses this exact query primitive for
fixed-k regression; it is not an indexed backend.

```v ignore
result := query_neighbors([[0.0, 0.0], [2.0, 1.0]], [[1.0, 1.0]], 1, .euclidean)!
println(result.indices)
println(result.distances)
```

See the [exact neighbor query example](../examples/ml_neighbor_query/README.md).

### K-Nearest Neighbors Regression

`KNNRegressor.new(training, targets, k: 5, metric: .euclidean)` constructs a
fixed-k regressor using `KNNRegressorConfig`; `.euclidean` and `.manhattan`
metrics are supported. Uniform weighting averages selected targets; distance
weighting uses inverse distance, averaging only exact-match targets when any
selected neighbor has zero distance. Use `predict` for one row or
`predict_batch` to preserve the order of multiple query rows.

The constructor requires nonempty, well-formed training data, one finite target
per feature row, and `1 <= k <= training row count`. Queries must match the
training feature width and contain finite values. Because this estimator always
selects `k` neighbors, there is no empty-neighborhood case; radius APIs are out
of scope. See the [KNN regression example](../examples/ml_knn_regression/README.md).

### Logistic Regression

Logistic Regression is used for binary classification tasks. As an observer model,
it automatically updates when data changes, recalculating internal statistics and
preparing for retraining.

### Support Vector Machine (SVM)

Support Vector Machine (SVM) is used for binary classification with support for
non-linear decision boundaries through kernel functions. As an observer model, it
marks itself for retraining when data changes.

### Decision Tree

Decision Tree can handle both classification and regression tasks. As an observer
model, it marks itself for retraining when data changes, allowing the tree to be
rebuilt with new data.

### Random Forest

Random Forest is an ensemble method combining multiple decision trees. As an
observer model, it marks itself for retraining when data changes, allowing the
entire forest to be rebuilt.

### Gaussian Naive Bayes

`GaussianNB` estimates Gaussian feature distributions for each class and
returns class predictions or normalized probabilities. `var_smoothing` times
the largest global feature variance is added to every class-feature variance;
a positive smoothing value also provides a variance floor when all features are
constant. Priors default to observed class frequencies and can be overridden
with `set_priors`.

```v ignore
mut data := Data.from_raw_xy_sep([
    [-2.0, -1.0],
    [-1.0, -1.0],
    [1.0, 1.0],
    [2.0, 1.0],
], [0.0, 0.0, 1.0, 1.0])!
model := GaussianNB.new(mut data, 'gaussian_nb')!
println(model.predict([1.5, 1.0])!)
println(model.predict_proba([1.5, 1.0])!)
```

Use `GaussianNB.new_with_smoothing` to choose a different smoothing value. The
model accepts finite `f64` features and finite numeric labels. Probabilities
follow ascending numeric class order. For streaming data, construct an empty
model with `GaussianNB.new_untrained` and call `partial_fit`; declare the full
class set on the first batch. `GaussianNBPartialFitConfig.sample_weights` can
provide finite non-negative sample weights. Incremental fitting retains only
weighted sufficient statistics, not the input batches; use
`class_weight_sums()` to inspect accumulated weight per class.
See the [streaming GaussianNB example](../examples/ml_gaussian_nb_streaming/README.md)
for a complete two-batch program.

## Logistic Regression JSON Persistence

The current persistence slice is limited to the fitted inference state of
`LogReg[f64]`. Save the schema-versioned JSON artifact with `save_json`, then
load an independent `LogRegArtifact` for prediction without the original
training data:

```v ignore
model.save_json('student_model.json')!
loaded := ml.load_logreg_artifact('student_model.json')!
probability := loaded.predict([3.5, 6.0])!
```

The version-1 artifact contains model/schema identifiers, feature count,
weights, bias, and a non-negative regularization parameter. Decoding validates
the exact field set, supported identifiers/version, feature dimensions, and
finite parameters. It uses JSON data decoding only and does not deserialize
executable code. This does not persist training data, observer state, optimizer
configuration, preprocessing pipelines, other estimators, or provide ONNX
export; it is not a general cross-version persistence contract. Artifacts are
limited to 64 MiB, and oversized JSON is rejected before decoding.

## Non-Observer Models

The following machine learning models in VSL do not require the observer pattern
and are trained once on a dataset without continuous updates.

### Linear Regression

Linear Regression is used for predicting a continuous target variable based on one
or more predictor variables. It is typically trained once on a dataset and used to
make predictions without requiring continuous updates. Hence, it is not implemented
as an observer model.

### Lasso Sample Weights

`Lasso.train_with_sample_weights(sample_weights)` fits the model using finite,
non-negative weights, one per sample. Zero-weight samples are ignored; the
weights must have a positive sum. Passing an empty slice assigns unit weight to
every sample. The data terms use the weights, and the L1 threshold scales with
their sum so integer weights match fitting duplicated observations. The
unweighted `train()` method uses the same solver with unit weights. Both methods
center features using the corresponding sample-weighted means and recover the
intercept from the weighted feature and target means.

See the [weighted Lasso example](../examples/ml_weighted_lasso/README.md) for a
complete program.

### Ridge and ElasticNet Regression

`Ridge` (`ml/ridge.v`) fits L2-regularized linear regression on top of `LinReg`
and `ParamsReg[f64]`, solving the weighted, centered least-squares objective
`0.5 * sum_i w_i (y_i - intercept_ - x_i^T coef_)^2 + 0.5 * alpha * ||coef_||_2^2`
via thin SVD (returning the minimum-norm solution when `alpha == 0.0`) with an
unpenalized intercept.
`ElasticNet` (`ml/elastic_net.v`) solves combined L1 + L2 coordinate descent
on weighted, centered features and targets, minimizing:

```text
(1 / (2 * W)) * sum_i w_i (y_i - intercept_ - x_i^T coef_)^2
  + 0.5 * alpha * l1_ratio * ||coef_||_1
  + 0.5 * alpha * (1 - l1_ratio) * ||coef_||_2^2
```

Here `l1_ratio = 1.0` matches `Lasso` and `l1_ratio = 0.0` matches `Ridge` with
penalty `alpha * W`.

Both estimators support `new_checked`, `train`, `train_with_sample_weights`,
`predict`, and `predict_checked`, rejecting invalid hyperparameters, empty or
mismatched training data, non-finite inputs, and invalid sample weights while
preserving prior fitted state on failed refits. See the
[weighted Ridge example](../examples/ml_weighted_ridge/README.md).

`Kmeans`, `KNN`, `LinReg`, and `LogReg` implement `vsl.plot.Plottable` through
their `to_plot()` methods, which return the same chart as `get_plotter()` without
rendering it. Use `vsl.plot.render(model)` to work with any of them through one
generic interface; see the [Plottable example](../examples/plot_plottable/README.md).

## Principal component analysis

`vsl.ml.PCA` reduces dimensionality with a symmetric Jacobi eigensolver on the
sample covariance matrix. It does not depend on a LAPACK backend.

```v
import vsl.ml

mut model := ml.PCA.new(1)!
scores := model.fit_transform([
	[1.0, 1.0],
	[2.0, 2.0],
	[3.0, 3.0],
	[4.0, 4.0],
])!
reconstructed := model.inverse_transform(scores)!
println('components: ${model.components}')
println('explained variance ratio: ${model.explained_variance_ratio}')
println('first reconstruction: ${reconstructed[0]}')
```

Components are sorted by descending explained variance and their signs are
fixed so the largest-magnitude coefficient is positive, which makes repeated
fits identical. `fit` requires at least two finite, equal-width samples and
`1 <= n_components <= n_features`. Rank-deficient data yields zero variances
rather than NaN. `transform` and `inverse_transform` validate shapes against
the fitted model; retaining all components reconstructs the training data to
round-off. See the [PCA example](../examples/ml_pca/README.md).

## Density-based clustering

`vsl.ml.Dbscan` clusters samples that are densely connected within `eps` and
labels every point that is not reachable from a core sample as noise (`-1`).
A point is a core sample when its `eps`-neighborhood contains at least
`min_samples` samples, including itself. Border points reachable from a core
sample join its cluster. The region query scans all samples, so fitting is
`O(n^2)`.

```v
import vsl.ml

mut model := ml.Dbscan.new(eps: 0.5, min_samples: 2)!
model.fit([
	[0.0, 0.0],
	[0.1, 0.0],
	[5.0, 5.0],
])!
println('labels: ${model.labels}')
println('clusters: ${model.n_clusters()}')
```

`labels` and `core_sample_indices` hold the fitted assignment and the indices
of core samples. Invalid options, ragged rows, and non-finite values are
rejected.

## Gaussian mixtures

`vsl.ml.GaussianMixture` fits full-covariance Gaussian components with
expectation-maximization, using seeded K-means++ initialization so repeated
fits are deterministic. `fit` stores `weights`, `means`, `covariances`,
`lower_bound` (the total log-likelihood), `n_iter`, and `converged`;
`predict`, `predict_proba`, `score`, `bic`, and `aic` operate on the fitted
model.

```v
import vsl.ml

mut model := ml.GaussianMixture.new(n_components: 2, seed: 1)!
model.fit([
	[-5.0, 0.0],
	[-4.9, 0.1],
	[5.0, 0.0],
	[5.1, -0.1],
])!
labels := model.predict([[-5.0, 0.0], [5.0, 0.0]])!
println('labels: ${labels}')
println('weights: ${model.weights}')
```

Covariances receive `reg_covar` on their diagonals, and a component whose
covariance is not positive definite makes `fit` return an error. Empty data,
ragged rows, non-finite values, and `n_components` larger than the sample count
are rejected.

## Model artifacts

Fitted `LinReg` models can be saved with `model.save_json(path)` and reloaded
with `load_linear_artifact(path)` or `LinearArtifact.from_json(text)`. Artifacts
carry a schema name, version, model identity, feature count, hyperparameters,
weights, and bias. Loading rejects an unknown schema, an unsupported version, a
different model identity, a weight-count mismatch, non-finite parameters, and
files over 64 MiB. Artifacts contain only inference state — no code or training
data is executed or retained. `LinearArtifact.predict(x)` reproduces the
fitted model's output.

```v
import vsl.ml

// after fitting `model` and saving with model.save_json('model.json')
artifact := ml.load_linear_artifact('model.json')!
println(artifact.predict([2.0])!)
```

See the [persistence example](../examples/ml_artifact/README.md).

Fitted `PCA` models can be saved with `model.save_json(path)` and reloaded with
`load_pca_artifact(path)` or `PcaArtifact.from_json(text)`. The artifact stores
the mean, components, explained variances, and fitted dimensions, and enforces
the same schema, version, model identity, field allowlist, size bound, and
finite-value checks as the linear artifacts. `PcaArtifact.transform(samples)`
reproduces `PCA.transform`.

## Regression trees

`DecisionTreeRegressor` adds a CART-style regression tree to the linear, Ridge,
Lasso, ElasticNet, and neighbor regressors. Splits minimize squared error;
candidates are feature midpoints scanned in ascending order, so ties are
resolved deterministically. `max_depth` limits tree growth and
`min_samples_leaf` prevents tiny leaves; `min_split_gain` can suppress splits
with negligible improvement.

```v
import vsl.ml

mut model := ml.DecisionTreeRegressor.new(4, 1, 0.0)!
model.fit([[f64(1.0)], [2.0], [3.0], [4.0]], [f64(0.0), 0.0, 10.0, 10.0])!
println(model.predict([f64(3.5)])!)
```

`fit` requires finite rectangular data and a matching finite target. `predict`
and `predict_many` validate feature counts and reject non-finite inputs;
`predict_many` also rejects an unfitted model for an empty batch.
SVR and boosting regressors remain open in #517.

### How this relates to `DecisionTree` and `RandomForest`

`vsl.ml` keeps two tree APIs with an intentional boundary:

- `DecisionTree` is an observer of `Data[f64]`: it retrains when the data
  changes, uses setters for its limits, and can split with gini, entropy, or
  `CriterionType.mse`. `RandomForest` ensembles these observer trees with
  bootstrap sampling and a per-split feature limit.
- `DecisionTreeRegressor` is a plain numeric-matrix model with the standalone
  `fit`/`predict` `!`-Result convention used by `KNNRegressor` and `LinReg`.
  It always minimizes squared error, validates every input explicitly, and
  does not observe mutable data.

They therefore do not share node or splitting internals: merging them would
couple an observer/panic-based API to an explicit-error API and change both.
For ensemble regression, use `RandomForest` with `CriterionType.mse`; for a
deterministic tree on plain matrices, use `DecisionTreeRegressor`.

See the [regression tree example](../examples/ml_regression_tree/README.md).

## Extra trees

`ExtraTreesRegressor` averages fully randomized regression trees: each split
draws a feature subset and a uniform threshold between that feature's observed
minimum and maximum, keeping the best positive-variance gain. Trees use all
samples (no bootstrap), `max_features: 0` means all features, and the seeded
generator makes repeated fits deterministic. `new` validates the ensemble
options; `fit` rejects empty, ragged, or non-finite inputs; `predict` and
`predict_many` require a fitted model.

```v
import vsl.ml

mut model := ml.ExtraTreesRegressor.new(n_estimators: 50, max_depth: 6, seed: 3)!
x := [[f64(0.0)], [1.0], [2.0], [3.0]]
y := [f64(0.0), 1.0, 4.0, 9.0]
model.fit(x, y)!
println(model.predict([1.5])!)
```

## Gradient boosting

`GradientBoostingRegressor` fits shallow regression trees to the residuals of
the current ensemble, starting from the target mean and scaling each tree by
the learning rate. `new` validates the estimator count, learning rate, and tree
limits; `fit` rejects empty, ragged, or non-finite samples and targets;
`predict`, `predict_many`, and `score` (R²) require a fitted model.

```v
import vsl.ml

mut model := ml.GradientBoostingRegressor.new(ml.GradientBoostingOptions{
	n_estimators:  50
	learning_rate: 0.2
	max_depth:     3
})!
x := [[f64(0.0)], [1.0], [2.0], [3.0]]
y := [f64(0.0), 1.0, 4.0, 9.0]
model.fit(x, y)!
println(model.predict([1.5])!)
println(model.score(x, y)!)
```

## Gradient boosting classifier

`GradientBoostingClassifier` fits regression trees to the negative gradient of
the binary logistic loss. Labels may be any two finite values: the lower label
is the negative class and the higher one the positive class, and
`predict_proba` returns the probability of the higher label. `new` validates
the boosting options, `fit` requires exactly two classes with finite rectangular
samples, and `predict`, `predict_many`, and `score` (accuracy) require a fitted
model.

```v
import vsl.ml

mut model := ml.GradientBoostingClassifier.new(n_estimators: 30, learning_rate: 0.3)!
x := [[f64(-1.0)], [-0.5], [0.5], [1.0]]
y := [f64(0.0), 0.0, 1.0, 1.0]
model.fit(x, y)!
println(model.predict_proba([0.75])!)
println(model.score(x, y)!)
```

## AdaBoost classifier

`AdaBoostClassifier` combines weighted decision stumps with the discrete
AdaBoost update. Class labels may be any two finite values; `classes_` is
sorted and the lower class maps to `-1` internally. `fit` uses uniform weights
and `fit_weighted` accepts non-negative per-sample weights. Fitting stops
early when no stump achieves weighted error below 0.5.

```v
import vsl.ml

mut model := ml.AdaBoostClassifier.new(10, 1.0)!
model.fit([[f64(1.0)], [2.0], [3.0], [4.0]], [f64(0.0), 0.0, 1.0, 1.0])!
println(model.predict([f64(3.5)])!)
println(model.predict_proba([f64(3.5)])!)
```

`decision_function` returns the signed ensemble score, `predict` returns the
original class label, `predict_proba` returns `[P(lower), P(upper)]`, and
`predict_many` validates a matrix. Features, thresholds, and polarities are
scanned in ascending order, so repeated fits are identical. Gradient
boosting, ExtraTrees, voting, and stacking remain open in #516.

See the [AdaBoost example](../examples/ml_adaboost/README.md).
