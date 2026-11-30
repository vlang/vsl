module ml

import json2
import math
import vsl.errors
import vsl.la

const linear_artifact_schema = 'vsl.ml.model'
const linear_artifact_model = 'linear_regression'
const linear_artifact_version = 1
const linear_artifact_max_size = 64 * 1024 * 1024
const linear_artifact_fields = ['schema', 'version', 'model', 'feature_count', 'degree', 'lambda',
	'weights', 'bias']

// LinearJSONArtifact is the on-disk shape written by save_json. Decoding uses
// a strict map[string]json2.Any instead, so a missing field can never default
// to zero silently.
struct LinearJSONArtifact {
pub:
	schema        string
	version       int
	model         string
	feature_count int
	degree        int
	lambda        f64
	weights       []f64
	bias          f64
}

// LinearArtifact stores validated inference state for a fitted LinReg without
// retaining its training data. Only schema version 1 is accepted.
pub struct LinearArtifact {
pub:
	schema        string
	version       int
	model         string
	feature_count int
	degree        int
	lambda        f64
	weights       []f64
	bias          f64
}

fn finite_artifact_value(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

// validate checks the artifact invariants shared by loading and prediction.
fn (artifact &LinearArtifact) validate() ! {
	// Zero features is valid: an intercept-only LinReg stores its target mean
	// as the bias with an empty weight vector.
	if artifact.feature_count < 0 || artifact.weights.len != artifact.feature_count {
		return errors.error('artifact feature count does not match its weights', .einval)
	}
	if artifact.degree < 0 {
		return errors.error('artifact hyperparameters are invalid', .einval)
	}
	if !finite_artifact_value(artifact.lambda) || artifact.lambda < 0.0 {
		return errors.error('artifact hyperparameters are invalid', .einval)
	}
	if !finite_artifact_value(artifact.bias) {
		return errors.error('artifact parameters must be finite', .einval)
	}
	for index, value in artifact.weights {
		if !finite_artifact_value(value) {
			return errors.error('artifact weight ${index} must be finite', .einval)
		}
	}
}

// predict returns the linear model's output for a feature row.
pub fn (artifact &LinearArtifact) predict(x []f64) !f64 {
	artifact.validate()!
	if x.len != artifact.feature_count {
		return errors.error('LinearArtifact expected ${artifact.feature_count} features, got ${x.len}',
			.einval)
	}
	for index, value in x {
		if !finite_artifact_value(value) {
			return errors.error('prediction feature ${index} must be finite', .einval)
		}
	}
	// Match LinReg.predict: accumulate xᵀweights first, then add the bias.
	// Adding the bias first drops it when a large first product rounds away.
	score := artifact.bias + la.vector_dot(x, artifact.weights)
	if !finite_artifact_value(score) {
		return errors.error('LinearArtifact prediction is not finite', .efailed)
	}
	return score
}

// n_features returns the feature count expected by this artifact.
pub fn (artifact &LinearArtifact) n_features() int {
	return artifact.feature_count
}

// save_json writes the fitted LinReg state as a versioned JSON artifact.
pub fn (model &LinReg) save_json(path string) ! {
	if !model.fitted {
		return errors.error('LinReg must be fitted before saving', .efailed)
	}
	weights := model.params.access_thetas()
	artifact := LinearJSONArtifact{
		schema:        linear_artifact_schema
		version:       linear_artifact_version
		model:         linear_artifact_model
		feature_count: weights.len
		degree:        model.params.get_degree()
		lambda:        model.params.get_lambda()
		weights:       weights.clone()
		bias:          model.params.get_bias()
	}
	validated := LinearArtifact{
		schema:        artifact.schema
		version:       artifact.version
		model:         artifact.model
		feature_count: artifact.feature_count
		degree:        artifact.degree
		lambda:        artifact.lambda
		weights:       artifact.weights
		bias:          artifact.bias
	}
	validated.validate()!
	// Shared atomic write: regular-file destination, temp file, read-back
	// verification and platform-specific replace (including Windows).
	write_logreg_artifact(path, json2.encode(artifact, prettify: true))!
}

// from_json parses and validates a versioned LinReg artifact. JSON is data
// only: no code or executable object is deserialized.
pub fn LinearArtifact.from_json(text string) !LinearArtifact {
	if text.len == 0 {
		return errors.error('model artifact text must not be empty', .einval)
	}
	if text.len > linear_artifact_max_size {
		return errors.error('model artifact exceeds the size limit', .erange)
	}
	fields := json2.decode[map[string]json2.Any](text, json2.DecoderOptions{
		strict: true
	}) or {
		return errors.error('could not parse model artifact: ${err.msg()}', .einval)
	}
	if fields.len != linear_artifact_fields.len {
		return errors.error('model artifact has an invalid field set', .einval)
	}
	for field in linear_artifact_fields {
		if field !in fields {
			return errors.error('model artifact is missing `${field}`', .einval)
		}
	}
	for field in fields.keys() {
		if field !in linear_artifact_fields {
			return errors.error('model artifact contains unsupported field `${field}`', .einval)
		}
	}

	schema := linear_json_string(fields, 'schema')!
	if schema != linear_artifact_schema {
		return errors.error('unrecognized model artifact schema', .einval)
	}
	version := linear_json_number(fields, 'version')!
	if math.floor(version) != version {
		return errors.error('model artifact version must be an integer', .einval)
	}
	if version != f64(linear_artifact_version) {
		return errors.error('unsupported model artifact version ${version}', .einval)
	}
	model := linear_json_string(fields, 'model')!
	if model != linear_artifact_model {
		return errors.error('artifact does not describe a linear regression model', .einval)
	}

	feature_count := linear_json_number(fields, 'feature_count')!
	if feature_count < 0.0 || math.floor(feature_count) != feature_count {
		return errors.error('artifact feature count must be a non-negative integer', .einval)
	}
	weights_value := fields['weights'] or {
		return errors.error('model artifact is missing `weights`', .einval)
	}
	if weights_value !is []json2.Any {
		return errors.error('model artifact `weights` must be an array', .einval)
	}
	weight_values := weights_value as []json2.Any
	if feature_count != f64(weight_values.len) {
		return errors.error('artifact feature count does not match its weights', .einval)
	}
	mut weights := []f64{cap: weight_values.len}
	for index, value in weight_values {
		weights << linear_json_number_value(value, 'weights[${index}]')!
	}

	degree := linear_json_number(fields, 'degree')!
	if degree < 0.0 || math.floor(degree) != degree {
		return errors.error('artifact degree must be a non-negative integer', .einval)
	}
	lambda := linear_json_number(fields, 'lambda')!
	bias := linear_json_number(fields, 'bias')!
	artifact := LinearArtifact{
		schema:        schema
		version:       int(version)
		model:         model
		feature_count: weights.len
		degree:        int(degree)
		lambda:        lambda
		weights:       weights
		bias:          bias
	}
	artifact.validate()!
	return artifact
}

// load_linear_artifact reads and validates a LinReg artifact from disk using
// the shared bounded regular-file reader.
pub fn load_linear_artifact(path string) !LinearArtifact {
	text := read_logreg_artifact(path)!
	return LinearArtifact.from_json(text)
}

fn linear_json_string(fields map[string]json2.Any, name string) !string {
	value := fields[name] or {
		return errors.error('model artifact is missing `${name}`', .einval)
	}
	if value !is string {
		return errors.error('model artifact `${name}` must be a string', .einval)
	}
	return value as string
}

fn linear_json_number(fields map[string]json2.Any, name string) !f64 {
	value := fields[name] or {
		return errors.error('model artifact is missing `${name}`', .einval)
	}
	return linear_json_number_value(value, name)
}

fn linear_json_number_value(value json2.Any, name string) !f64 {
	if value !is f64 {
		return errors.error('model artifact `${name}` must be a number', .einval)
	}
	number := value as f64
	if !finite_artifact_value(number) {
		return errors.error('model artifact `${name}` must be finite', .einval)
	}
	return number
}
