module ml

import json2
import math
import vsl.errors

const pca_artifact_schema = 'vsl.ml.model'
const pca_artifact_model = 'pca'
const pca_artifact_version = 1
const pca_artifact_max_size = 64 * 1024 * 1024
const pca_artifact_fields = ['schema', 'version', 'model', 'n_components', 'n_samples', 'n_features',
	'mean', 'components', 'explained_variance', 'explained_variance_ratio']

// PcaArtifact stores validated inference state for a fitted PCA without
// retaining its training data. Only schema version 1 is accepted.
pub struct PcaArtifact {
pub:
	schema                   string
	version                  int
	model                    string
	n_components             int
	n_samples                int
	n_features               int
	mean                     []f64
	components               [][]f64
	explained_variance       []f64
	explained_variance_ratio []f64
}

// validate checks the artifact invariants shared by loading and projection.
pub fn (artifact &PcaArtifact) validate() ! {
	if artifact.n_components < 1 || artifact.n_samples < 0 || artifact.n_features < 1 {
		return errors.error('PCA artifact dimensions are invalid', .einval)
	}
	if artifact.mean.len != artifact.n_features {
		return errors.error('PCA artifact mean does not match its feature count', .einval)
	}
	if artifact.components.len != artifact.n_components {
		return errors.error('PCA artifact component count does not match', .einval)
	}
	if artifact.explained_variance.len != artifact.n_components
		|| artifact.explained_variance_ratio.len != artifact.n_components {
		return errors.error('PCA artifact explained variance does not match', .einval)
	}
	for value in artifact.mean {
		if !finite_artifact_value(value) {
			return errors.error('PCA artifact mean must be finite', .einval)
		}
	}
	for row_index, row in artifact.components {
		if row.len != artifact.n_features {
			return errors.error('PCA artifact component ${row_index} has the wrong length',
				.einval)
		}
		for value in row {
			if !finite_artifact_value(value) {
				return errors.error('PCA artifact components must be finite', .einval)
			}
		}
	}
	for index, value in artifact.explained_variance {
		if !finite_artifact_value(value) || value < 0.0 {
			return errors.error('PCA artifact explained variance ${index} is invalid', .einval)
		}
	}
	for index, value in artifact.explained_variance_ratio {
		if !finite_artifact_value(value) || value < 0.0 {
			return errors.error('PCA artifact explained ratio ${index} is invalid', .einval)
		}
	}
}

// transform projects samples onto the fitted principal components.
pub fn (artifact &PcaArtifact) transform(data [][]f64) ![][]f64 {
	artifact.validate()!
	if data.len == 0 {
		return errors.error('PCA artifact transform requires samples', .einval)
	}
	mut result := [][]f64{len: data.len, init: []f64{len: artifact.n_components}}
	for sample, row in data {
		if row.len != artifact.n_features {
			return errors.error('PCA artifact expected ${artifact.n_features} features, got ${row.len}',
				.einval)
		}
		for feature in row {
			if !finite_artifact_value(feature) {
				return errors.error('PCA artifact features must be finite', .einval)
			}
		}
		for component in 0 .. artifact.n_components {
			mut sum := 0.0
			for feature in 0 .. artifact.n_features {
				sum += (row[feature] - artifact.mean[feature]) * artifact.components[component][feature]
			}
			result[sample][component] = sum
		}
	}
	return result
}

// save_json writes the fitted PCA state as a versioned JSON artifact.
pub fn (model &PCA) save_json(path string) ! {
	if model.n_samples == 0 || model.components.len != model.n_components
		|| model.mean.len != model.n_features {
		return errors.error('ml.PCA: model must be fitted before saving', .efailed)
	}
	artifact := PcaArtifact{
		schema:                   pca_artifact_schema
		version:                  pca_artifact_version
		model:                    pca_artifact_model
		n_components:             model.n_components
		n_samples:                model.n_samples
		n_features:               model.n_features
		mean:                     model.mean.clone()
		components:               model.components.clone()
		explained_variance:       model.explained_variance.clone()
		explained_variance_ratio: model.explained_variance_ratio.clone()
	}
	artifact.validate()!
	write_logreg_artifact(path, json2.encode(artifact, prettify: true))!
}

// from_json parses and validates a versioned PCA artifact. JSON is data only:
// no code or executable object is deserialized.
pub fn PcaArtifact.from_json(text string) !PcaArtifact {
	if text.len == 0 {
		return errors.error('model artifact text must not be empty', .einval)
	}
	if text.len > pca_artifact_max_size {
		return errors.error('model artifact exceeds the size limit', .erange)
	}
	fields := json2.decode[map[string]json2.Any](text, json2.DecoderOptions{
		strict: true
	}) or {
		return errors.error('could not parse model artifact: ${err.msg()}', .einval)
	}
	for field in pca_artifact_fields {
		if field !in fields {
			return errors.error('model artifact is missing `${field}`', .einval)
		}
	}
	for field in fields.keys() {
		if field !in pca_artifact_fields {
			return errors.error('model artifact contains unsupported field `${field}`', .einval)
		}
	}

	schema := linear_json_string(fields, 'schema')!
	if schema != pca_artifact_schema {
		return errors.error('unrecognized model artifact schema', .einval)
	}
	version := linear_json_number(fields, 'version')!
	if math.floor(version) != version {
		return errors.error('model artifact version must be an integer', .einval)
	}
	if version != f64(pca_artifact_version) {
		return errors.error('unsupported model artifact version ${version}', .einval)
	}
	model := linear_json_string(fields, 'model')!
	if model != pca_artifact_model {
		return errors.error('artifact does not describe a PCA model', .einval)
	}
	component_count := linear_json_number(fields, 'n_components')!
	if component_count < 1.0 || math.floor(component_count) != component_count {
		return errors.error('artifact component count must be a positive integer', .einval)
	}
	sample_count := linear_json_number(fields, 'n_samples')!
	if sample_count < 0.0 || math.floor(sample_count) != sample_count {
		return errors.error('artifact sample count must be a non-negative integer', .einval)
	}
	feature_count := linear_json_number(fields, 'n_features')!
	if feature_count < 1.0 || math.floor(feature_count) != feature_count {
		return errors.error('artifact feature count must be a positive integer', .einval)
	}
	mean := pca_json_vector(fields, 'mean')!
	components := pca_json_matrix(fields, 'components')!
	explained_variance := pca_json_vector(fields, 'explained_variance')!
	explained_variance_ratio := pca_json_vector(fields, 'explained_variance_ratio')!
	artifact := PcaArtifact{
		schema:                   schema
		version:                  int(version)
		model:                    model
		n_components:             int(component_count)
		n_samples:                int(sample_count)
		n_features:               int(feature_count)
		mean:                     mean
		components:               components
		explained_variance:       explained_variance
		explained_variance_ratio: explained_variance_ratio
	}
	artifact.validate()!
	return artifact
}

// load_pca_artifact reads and validates a PCA artifact from disk using the
// shared bounded regular-file reader.
pub fn load_pca_artifact(path string) !PcaArtifact {
	text := read_logreg_artifact(path)!
	return PcaArtifact.from_json(text)
}

fn pca_json_vector(fields map[string]json2.Any, name string) ![]f64 {
	value := fields[name] or {
		return errors.error('model artifact is missing `${name}`', .einval)
	}
	if value !is []json2.Any {
		return errors.error('model artifact `${name}` must be an array', .einval)
	}
	mut result := []f64{}
	for index, entry in value as []json2.Any {
		result << linear_json_number_value(entry, '${name}[${index}]')!
	}
	return result
}

fn pca_json_matrix(fields map[string]json2.Any, name string) ![][]f64 {
	value := fields[name] or {
		return errors.error('model artifact is missing `${name}`', .einval)
	}
	if value !is []json2.Any {
		return errors.error('model artifact `${name}` must be an array', .einval)
	}
	mut result := [][]f64{}
	for row_index, row_value in value as []json2.Any {
		if row_value !is []json2.Any {
			return errors.error('model artifact `${name}[${row_index}]` must be an array',
				.einval)
		}
		mut row := []f64{}
		for column_index, entry in row_value as []json2.Any {
			row << linear_json_number_value(entry, '${name}[${row_index}][${column_index}]')!
		}
		result << row
	}
	return result
}
