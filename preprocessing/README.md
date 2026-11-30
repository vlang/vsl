# VSL Preprocessing Module

The `vsl.preprocessing` module provides utilities for data preprocessing
commonly used in machine learning pipelines.

Numeric transformers implement a shared fit/transform contract and can be
composed with `preprocessing.Pipeline`. Fit the pipeline on training data only,
then reuse its learned state for validation, test, and inference data.

## Features

### Scalers

- **StandardScaler**: Standardizes features by removing the mean and scaling
  to unit variance (Z-score normalization)
- **MinMaxScaler**: Transforms features by scaling to a given range (default [0, 1])
- **RobustScaler**: Scales features using statistics robust to outliers (median and IQR)

### Imputation

- **SimpleImputer**: Learns per-feature mean, median, or constant replacements
  for NaN values from training data and reuses them during inference

### Encoders

- **LabelEncoder**: Encodes categorical labels as integers
- **OneHotEncoder**: Encodes categorical features as one-hot numeric arrays
- **OrdinalEncoder**: Encodes categorical features as ordinal integers

### Binning

- **cut**: Bins values into discrete intervals using equal-width binning
- **qcut**: Bins values using quantile-based (equal-frequency) binning
- **Binner**: Fitted binning transformer for consistent bin assignment

### Polynomial Features

- **PolynomialFeatures**: Generates polynomial powers and feature interactions

### Feature Selection

- **VarianceThreshold**: Removes features whose training-set variance is at or
  below a configured threshold

### Numeric Pipelines

- **MatrixTransformer**: Common interface for fitted numeric transformations
- **Pipeline**: Fits named transformations in sequence and tracks output feature names

## Quick Start

### Standard Scaling (Z-Score Normalization)

```v
import vsl.preprocessing

data := [[1.0, 2.0], [3.0, 4.0], [5.0, 6.0]]

mut scaler := preprocessing.StandardScaler.new()
scaled := scaler.fit_transform(data)!

// Inverse transform to recover original values
recovered := scaler.inverse_transform(scaled)!
```

### Min-Max Scaling

```v
import vsl.preprocessing

data := [[0.0], [50.0], [100.0]]

// Scale to [0, 1] range
mut scaler := preprocessing.MinMaxScaler.new(0.0, 1.0)
scaled := scaler.fit_transform(data)!
// Result: [[0.0], [0.5], [1.0]]

// Or scale to custom range [-1, 1]
mut scaler2 := preprocessing.MinMaxScaler.new(-1.0, 1.0)
scaled2 := scaler2.fit_transform(data)!
// Result: [[-1.0], [0.0], [1.0]]
```

### Robust Scaling

```v
import vsl.preprocessing

// Data with outliers
data := [[1.0], [2.0], [3.0], [4.0], [5.0], [100.0]]

mut scaler := preprocessing.RobustScaler.new()
scaled := scaler.fit_transform(data)!
// Uses median and IQR, so outlier has less effect
```

### Missing Values

`SimpleImputer` treats NaN as missing and learns its statistics only from the
matrix passed to `fit` or `fit_transform`. Mean and median strategies return an
error for a feature containing no observed values; constant imputation can fill
such a feature.

```v
import math
import vsl.preprocessing

missing := math.nan()
training := [[1.0, missing], [3.0, 4.0]]
mut imputer := preprocessing.SimpleImputer.new(.mean, 0.0)
_ := imputer.fit_transform(training)!

inference := imputer.transform([[missing, 10.0]])!
// The first feature uses the training mean (2), not an inference statistic.
assert inference == [[2.0, 10.0]]
```

### Label Encoding

```v
import vsl.preprocessing

labels := ['cat', 'dog', 'bird', 'cat', 'dog']

mut encoder := preprocessing.LabelEncoder.new()
encoded := encoder.fit_transform(labels)!
// Result: [0, 1, 2, 0, 1] (order depends on first occurrence)

// Inverse transform
decoded := encoder.inverse_transform(encoded)!
// Result: ['cat', 'dog', 'bird', 'cat', 'dog']
```

### One-Hot Encoding

```v
import vsl.preprocessing

data := [['red'], ['blue'], ['green'], ['red']]

mut encoder := preprocessing.OneHotEncoder.new(false)
encoded := encoder.fit_transform(data)!
// Result: [[1,0,0], [0,1,0], [0,0,1], [1,0,0]]

// Get feature names
names := encoder.get_feature_names(['color'])!
// Result: ['color_red', 'color_blue', 'color_green']

// Dummy encoding (drop first category)
mut dummy_encoder := preprocessing.OneHotEncoder.new(true)
dummy := dummy_encoder.fit_transform(data)!
// Result: [[0,0], [1,0], [0,1], [0,0]]
```

### Binning

```v
import vsl.preprocessing

values := [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0]

// Equal-width binning
result := preprocessing.cut(values, 2, ['low', 'high'])!

// Quantile binning (equal-frequency)
result2 := preprocessing.qcut(values, 4, ['Q1', 'Q2', 'Q3', 'Q4'])!

// Using Binner for consistent transformation
mut binner := preprocessing.Binner.new(3, .uniform, ['small', 'medium', 'large'])
binner.fit(values)!
binned := binner.transform(values)!
```

### Polynomial Features

```v
import vsl.preprocessing

data := [[2.0, 3.0], [4.0, 5.0]]
features := preprocessing.PolynomialFeatures{
	degree: 2
}
expanded := features.transform(data)!
// Columns: [bias, x1, x2, x1^2, x1*x2, x2^2]
// First row: [1, 2, 3, 4, 6, 9]
```

Set `interaction_only: true` to exclude repeated input features in a term, or
`include_bias: false` to omit the leading column of ones.

### Variance-based feature selection

```v
import vsl.preprocessing

training := [[1.0, 7.0], [3.0, 7.0], [5.0, 7.0]]
mut selector := preprocessing.VarianceThreshold.new(0.0)
selected := selector.fit_transform(training)!
assert selector.get_support()! == [0]
assert selector.get_feature_names_out(['signal', 'constant'])! == ['signal']
```

`VarianceThreshold` uses population variance and keeps columns whose variance
is strictly greater than `threshold`. Fit it on training data only, then reuse
the fitted selector to transform validation, test, or inference data. Fitting
requires a non-empty rectangular matrix of finite values; a threshold that
removes every feature returns an error. It implements `MatrixTransformer` and
can be used as a named step in `Pipeline`.

### Leakage-safe numeric pipeline

```v
import math
import vsl.preprocessing

missing := math.nan()
training := [[1.0, missing], [3.0, 4.0]]
mut pipeline := preprocessing.Pipeline.new([
	preprocessing.PipelineStep{
		name:        'impute'
		transformer: preprocessing.SimpleImputer.new(.mean, 0.0)
	},
	preprocessing.PipelineStep{
		name:        'scale'
		transformer: preprocessing.StandardScaler.new()
	},
])!

scaled_training := pipeline.fit_transform(training, ['age', 'income'])!
inference := pipeline.transform([[missing, 10.0]])!
names := pipeline.get_feature_names_out()!
```

An empty feature-name slice asks the pipeline to generate `x0`, `x1`, etc.
Transformers that change feature count, such as `PolynomialFeatures`, update
the tracked names in their output order.

## API Reference

### StandardScaler

| Method                 | Description                     |
|------------------------|---------------------------------|
| `new()`                | Creates a new StandardScaler    |
| `fit(x)`               | Computes mean and std from data |
| `transform(x)`         | Applies standardization         |
| `fit_transform(x)`     | Fits and transforms in one step |
| `inverse_transform(x)` | Reverses standardization        |

**Attributes after fitting:**

- `mean_`: Mean of each feature
- `std_`: Standard deviation of each feature

### MinMaxScaler

| Method                          | Description                       |
|---------------------------------|-----------------------------------|
| `new(feature_min, feature_max)` | Creates scaler with desired range |
| `fit(x)`                        | Computes min and max from data    |
| `transform(x)`                  | Applies min-max scaling           |
| `fit_transform(x)`              | Fits and transforms in one step   |
| `inverse_transform(x)`          | Reverses scaling                  |

### RobustScaler

| Method             | Description                       |
|--------------------|-----------------------------------|
| `new()`            | Creates a new RobustScaler        |
| `fit(x)`           | Computes median and IQR from data |
| `transform(x)`     | Applies robust scaling            |
| `fit_transform(x)` | Fits and transforms in one step   |

### SimpleImputer

| Method                      | Description                                     |
|-----------------------------|-------------------------------------------------|
| `new(strategy, fill_value)` | Creates a NaN imputer                           |
| `fit(x)`                    | Learns one replacement value per feature        |
| `transform(x)`              | Replaces NaNs using learned training statistics |
| `fit_transform(x)`          | Fits and transforms in one step                 |

**ImputationStrategy:**

- `.mean`: Mean of observed values per feature
- `.median`: Median of observed values per feature
- `.constant`: The configured `fill_value`

`fill_value` is ignored for mean and median strategies.
Matrices must be rectangular and contain at least one feature. Transformations
must preserve the fitted feature count. Empty inference batches are accepted.
Mean and median fitting fails if any feature contains only NaNs; constant
imputation supports all-NaN features. Only NaN is considered missing. Fitted
state is held in memory; serialization remains outside this pipeline slice.

### LabelEncoder

| Method                 | Description                      |
|------------------------|----------------------------------|
| `new()`                | Creates a new LabelEncoder       |
| `fit(y)`               | Learns unique classes            |
| `transform(y)`         | Encodes labels to integers       |
| `fit_transform(y)`     | Fits and transforms in one step  |
| `inverse_transform(y)` | Converts integers back to labels |

### OneHotEncoder

| Method                           | Description                                    |
|----------------------------------|------------------------------------------------|
| `new(drop_first)`                | Creates encoder; drop_first for dummy encoding |
| `fit(x)`                         | Learns categories for each feature             |
| `transform(x)`                   | Applies one-hot encoding                       |
| `fit_transform(x)`               | Fits and transforms in one step                |
| `get_feature_names(input_names)` | Returns output feature names                   |

### Binner

| Method                          | Description                            |
|---------------------------------|----------------------------------------|
| `new(n_bins, strategy, labels)` | Creates binner with specified strategy |
| `fit(values)`                   | Computes bin edges                     |
| `transform(values)`             | Assigns values to bins                 |
| `fit_transform(values)`         | Fits and transforms in one step        |
| `transform_to_indices(values)`  | Returns bin indices instead of labels  |

**BinningStrategy:**

- `.uniform`: Equal-width bins
- `.quantile`: Equal-frequency bins

### PolynomialFeatures

| Field                                   | Description                                           |
|-----------------------------------------|-------------------------------------------------------|
| `degree`                                | Maximum polynomial degree (default 2)                 |
| `interaction_only`                      | Use each input feature at most once in each term      |
| `include_bias`                          | Add a leading column of ones (default true)           |
| `transform(data)`                       | Expands a rectangular matrix into polynomial features |
| `get_feature_names_out(input_features)` | Returns names in transform output order               |

### VarianceThreshold

| Method                                  | Description                                                                  |
|-----------------------------------------|------------------------------------------------------------------------------|
| `new(threshold)`                        | Creates a selector that keeps population variance greater than the threshold |
| `fit(data)`                             | Learns per-feature variances and retained columns from training data         |
| `transform(data)`                       | Selects the fitted columns in their original order                           |
| `fit_transform(data)`                   | Fits and selects in one step                                                 |
| `get_support()`                         | Returns retained input-column indices                                        |
| `get_feature_names_out(input_features)` | Returns names for the retained columns                                       |

### Numeric Pipeline

| API                                  | Description                                             |
|--------------------------------------|---------------------------------------------------------|
| `Pipeline.new(steps)`                | Creates a pipeline from named `PipelineStep` values     |
| `PipelineStep{name, transformer}`    | Associates a unique name with a `MatrixTransformer`     |
| `fit(data, feature_names)`           | Fits steps in sequence; `[]` generates `x0`, `x1`, etc. |
| `fit_transform(data, feature_names)` | Fits the steps and returns training features            |
| `transform(data)`                    | Reuses fitted state and validates input/output widths   |
| `get_feature_names_out()`            | Returns the output names learned during fitting         |

`MatrixTransformer` requires `fit`, `transform`, and
`get_feature_names_out`. `StandardScaler`, `MinMaxScaler`, `RobustScaler`,
`SimpleImputer`, `PolynomialFeatures`, and `VarianceThreshold` implement it.
String encoders and serialization are not yet integrated with this numeric
pipeline.

## Integration with ML Pipeline

```v
import vsl.preprocessing
import vsl.inout.csv
import vsl.ml

// Load data
csv_data := csv.read_csv('data.csv', csv.CsvReadConfig{ skip_header: true })!

// Scale features
mut scaler := preprocessing.StandardScaler.new()
scaled_data := scaler.fit_transform(csv_data.data)!

// Create ML Data object
mut data := ml.Data.from_raw_xy(scaled_data)!

// Train model
mut model := ml.LinReg.new(mut data, 'my_model')
model.train()

// For new predictions, use the same scaler
new_data := [[1.0, 2.0, 3.0]]
scaled_new := scaler.transform(new_data)!
prediction := model.predict(scaled_new[0])
```

## Sequential feature selection

`SequentialForwardSelector` and `RFE` add features greedily or remove the least
useful ones until `k` remain. Both take a `SubsetScoreFn` supplied by the caller:

```v ignore
pub type SubsetScoreFn = fn (data [][]f64, target []f64, features []int) !f64
```

Because the scorer receives the exact training matrix and feature indices, the
caller can implement cross-validation inside it and keep validation rows out of
fitting. Ties are broken by the lowest feature index, so repeated fits are
identical. Both selectors expose `fit`, `transform`, `fit_transform`,
`get_support`, and `get_feature_names_out`, and reject non-finite data, invalid
`k`/`step`, and non-finite scorer results.

```v
import vsl.preprocessing

fn score(data [][]f64, target []f64, features []int) !f64 {
	// For example: cross-validated score of a model using only `features`.
	return 0.0
}

data := [[f64(1.0), 2.0], [2.0, 3.0], [3.0, 1.0], [4.0, 4.0]]
target := [f64(0.0), 1.0, 0.0, 1.0]
mut selector := preprocessing.SequentialForwardSelector.new(2, score)
selected := selector.fit_transform(data, target)!
println(selector.get_support()!)
```

`RFE.new(k, step, score_fn)` removes up to one weakest feature per round (adjust
`step` for batch removal) and records the score after each round in `scores_`.

## Scaler artifacts

Fitted `StandardScaler` and `MinMaxScaler` instances can be saved with
`save_json(path)` and reloaded with `load_scaler_artifact(path)`. An artifact
carries a schema name, version, scaler kind, feature count, and the fitted
statistics. Loading uses strict JSON with exact field/type validation: missing,
extra, or wrongly typed fields are rejected, and explicit numeric zeros are
preserved. It rejects unknown schemas or versions, unknown scaler kinds,
malformed state, non-positive scales/ranges, inverted min-max output ranges,
non-regular files, and payloads over 16 MiB. Saving writes to a private sibling
temporary directory, verifies the bytes by reading them back, and atomically
replaces the destination (including Windows `MoveFileExW`).

```v
import vsl.preprocessing

data := [[f64(1.0), 2.0], [3.0, 4.0], [5.0, 8.0]]
mut scaler := preprocessing.StandardScaler.new()
scaler.fit(data)!
scaler.save_json('scaler.json')!
artifact := preprocessing.load_scaler_artifact('scaler.json')!
transformed := artifact.transform(data)!
```

`ScalerArtifact.transform` applies the same formula as the original estimator,
including the configured min-max output range, and validates row widths and
finite inputs. Artifacts contain no code or training samples.

## See Also

- [CSV Module](../inout/csv/README.md)
- [Machine Learning](../ml/README.md)
- [Metrics](../metrics/README.md)
