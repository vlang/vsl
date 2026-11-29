module ml

import json2
import math
import os
import vsl.errors
import vsl.la

const linear_artifact_schema = 'vsl.ml.model'
const linear_artifact_model = 'linear_regression'
const linear_artifact_version = 1
const linear_artifact_max_size = 64 * 1024 * 1024

struct LinearJSONArtifact {
pub:
	schema        string
	version       int
	model         string
	feature_count int
	degree        int
	lambda        f64
	weights       []f64
	bias          f64 @[required]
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

// predict returns the linear model's output for a feature row.
pub fn (artifact &LinearArtifact) predict(x []f64) !f64 {
	if x.len != artifact.feature_count {
		return errors.error('LinearArtifact expected ${artifact.feature_count} features, got ${x.len}',
			.einval)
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

fn validate_linear_artifact(artifact LinearJSONArtifact) !LinearArtifact {
	if artifact.schema != linear_artifact_schema {
		return errors.error('unrecognized model artifact schema', .einval)
	}
	if artifact.version != linear_artifact_version {
		return errors.error('unsupported model artifact version ${artifact.version}', .einval)
	}
	if artifact.model != linear_artifact_model {
		return errors.error('artifact does not describe a linear regression model', .einval)
	}
	// Zero features is valid: an intercept-only LinReg stores its target mean
	// as the bias with an empty weight vector.
	if artifact.feature_count < 0 || artifact.weights.len != artifact.feature_count {
		return errors.error('artifact feature count does not match its weights', .einval)
	}
	if artifact.degree < 0 || artifact.lambda < 0.0 {
		return errors.error('artifact hyperparameters are invalid', .einval)
	}
	if !finite_artifact_value(artifact.lambda) || !finite_artifact_value(artifact.bias) {
		return errors.error('artifact parameters must be finite', .einval)
	}
	for value in artifact.weights {
		if !finite_artifact_value(value) {
			return errors.error('artifact weights must be finite', .einval)
		}
	}
	return LinearArtifact{
		schema:        artifact.schema
		version:       artifact.version
		model:         artifact.model
		feature_count: artifact.feature_count
		degree:        artifact.degree
		lambda:        artifact.lambda
		weights:       artifact.weights.clone()
		bias:          artifact.bias
	}
}

// save_json writes the fitted LinReg state as a versioned JSON artifact.
pub fn (model &LinReg) save_json(path string) ! {
	if path.len == 0 {
		return errors.error('artifact path must not be empty', .einval)
	}
	if model.params == nil {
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
	_ = validate_linear_artifact(artifact) or {
		return err
	}
	os.write_file(path, json2.encode(artifact, prettify: true)) or {
		return errors.error('could not write model artifact: ${err}', .efailed)
	}
}

// from_json parses and validates a versioned LinReg artifact.
pub fn LinearArtifact.from_json(text string) !LinearArtifact {
	if text.len == 0 {
		return errors.error('model artifact text must not be empty', .einval)
	}
	decoded := json2.decode[LinearJSONArtifact](text) or {
		return errors.error('could not parse model artifact: ${err}', .einval)
	}
	return validate_linear_artifact(decoded)
}

// load_linear_artifact reads and validates a LinReg artifact from disk.
pub fn load_linear_artifact(path string) !LinearArtifact {
	stat := os.stat(path) or {
		return errors.error('could not stat model artifact: ${err}', .efailed)
	}
	if stat.size > linear_artifact_max_size {
		return errors.error('model artifact exceeds the size limit', .erange)
	}
	text := os.read_file(path) or {
		return errors.error('could not read model artifact: ${err}', .efailed)
	}
	// The stat check happens before the read; enforce the cap on what was
	// actually loaded too, in case the file grew in between.
	if text.len > linear_artifact_max_size {
		return errors.error('model artifact exceeds the size limit', .erange)
	}
	return LinearArtifact.from_json(text)
}
