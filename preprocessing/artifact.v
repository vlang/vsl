module preprocessing

import json2
import math
import os
import vsl.errors

const scaler_artifact_schema = 'vsl.preprocessing.scaler'
const scaler_artifact_version = 1
const scaler_artifact_max_size = 16 * 1024 * 1024

pub enum ScalerKind {
	standard
	minmax
}

struct ScalerJSONArtifact {
pub:
	schema      string
	version     int
	kind        string
	n_features  int
	mean_       []f64 @[omitempty]
	std_        []f64 @[omitempty]
	min_        []f64 @[omitempty]
	max_        []f64 @[omitempty]
	data_range_ []f64 @[omitempty]
	feature_min f64
	feature_max f64
}

// ScalerArtifact is a validated, portable copy of a fitted scaler's state.
// It holds no code and no training data.
pub struct ScalerArtifact {
pub:
	kind        ScalerKind
	n_features  int
	mean_       []f64
	std_        []f64
	min_        []f64
	max_        []f64
	data_range_ []f64
	feature_min f64
	feature_max f64
}

fn artifact_finite(values []f64) bool {
	for value in values {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return false
		}
	}
	return true
}

fn validate_scaler_artifact(raw ScalerJSONArtifact) !ScalerArtifact {
	if raw.schema != scaler_artifact_schema {
		return errors.error('unrecognized preprocessing artifact schema', .einval)
	}
	if raw.version != scaler_artifact_version {
		return errors.error('unsupported preprocessing artifact version ${raw.version}', .einval)
	}
	if raw.n_features <= 0 {
		return errors.error('artifact feature count must be positive', .einval)
	}
	expected := raw.n_features
	if raw.kind == 'standard' {
		if raw.mean_.len != expected || raw.std_.len != expected {
			return errors.error('standard scaler artifact has malformed state', .einval)
		}
		if !artifact_finite(raw.mean_) || !artifact_finite(raw.std_) {
			return errors.error('standard scaler artifact must be finite', .einval)
		}
		for value in raw.std_ {
			if value == 0.0 {
				return errors.error('standard scaler artifact has a zero scale', .einval)
			}
		}
		return ScalerArtifact{
			kind:        .standard
			n_features:  expected
			mean_:       raw.mean_.clone()
			std_:        raw.std_.clone()
			min_:        []
			max_:        []
			data_range_: []
			feature_min: 0.0
			feature_max: 1.0
		}
	}
	if raw.kind == 'minmax' {
		if raw.min_.len != expected || raw.max_.len != expected
			|| raw.data_range_.len != expected {
			return errors.error('min-max scaler artifact has malformed state', .einval)
		}
		if !artifact_finite(raw.min_) || !artifact_finite(raw.max_)
			|| !artifact_finite(raw.data_range_) {
			return errors.error('min-max scaler artifact must be finite', .einval)
		}
		if math.is_nan(raw.feature_min) || math.is_inf(raw.feature_min, 0)
			|| math.is_nan(raw.feature_max) || math.is_inf(raw.feature_max, 0) {
			return errors.error('min-max artifact range must be finite', .einval)
		}
		for value in raw.data_range_ {
			if value == 0.0 {
				return errors.error('min-max scaler artifact has a zero range', .einval)
			}
		}
		return ScalerArtifact{
			kind:        .minmax
			n_features:  expected
			mean_:       []
			std_:        []
			min_:        raw.min_.clone()
			max_:        raw.max_.clone()
			data_range_: raw.data_range_.clone()
			feature_min: raw.feature_min
			feature_max: raw.feature_max
		}
	}
	return errors.error('unrecognized scaler kind in artifact', .einval)
}

fn write_scaler_artifact(path string, raw ScalerJSONArtifact) ! {
	if path.len == 0 {
		return errors.error('artifact path must not be empty', .einval)
	}
	_ = validate_scaler_artifact(raw) or {
		return err
	}
	os.write_file(path, json2.encode(raw, prettify: true)) or {
		return errors.error('could not write scaler artifact: ${err}', .efailed)
	}
}

// save_json writes a fitted StandardScaler as a versioned artifact.
pub fn (scaler &StandardScaler) save_json(path string) ! {
	if !scaler.fitted {
		return errors.error('StandardScaler must be fitted before saving', .efailed)
	}
	write_scaler_artifact(path, ScalerJSONArtifact{
		schema:      scaler_artifact_schema
		version:     scaler_artifact_version
		kind:        'standard'
		n_features:  scaler.n_features
		mean_:       scaler.mean_.clone()
		std_:        scaler.std_.clone()
		min_:        []
		max_:        []
		data_range_: []
		feature_min: 0.0
		feature_max: 1.0
	}) or {
		return err
	}
}

// save_json writes a fitted MinMaxScaler as a versioned artifact.
pub fn (scaler &MinMaxScaler) save_json(path string) ! {
	if !scaler.fitted {
		return errors.error('MinMaxScaler must be fitted before saving', .efailed)
	}
	write_scaler_artifact(path, ScalerJSONArtifact{
		schema:      scaler_artifact_schema
		version:     scaler_artifact_version
		kind:        'minmax'
		n_features:  scaler.n_features
		mean_:       []
		std_:        []
		min_:        scaler.min_.clone()
		max_:        scaler.max_.clone()
		data_range_: scaler.data_range_.clone()
		feature_min: scaler.feature_min
		feature_max: scaler.feature_max
	}) or {
		return err
	}
}

// from_json parses and validates a scaler artifact.
pub fn ScalerArtifact.from_json(text string) !ScalerArtifact {
	if text.len == 0 {
		return errors.error('scaler artifact text must not be empty', .einval)
	}
	decoded := json2.decode[ScalerJSONArtifact](text) or {
		return errors.error('could not parse scaler artifact: ${err}', .einval)
	}
	return validate_scaler_artifact(decoded)
}

// load_scaler_artifact reads a scaler artifact from disk.
pub fn load_scaler_artifact(path string) !ScalerArtifact {
	stat := os.stat(path) or {
		return errors.error('could not stat scaler artifact: ${err}', .efailed)
	}
	if stat.size > scaler_artifact_max_size {
		return errors.error('scaler artifact exceeds the size limit', .erange)
	}
	text := os.read_file(path) or {
		return errors.error('could not read scaler artifact: ${err}', .efailed)
	}
	return ScalerArtifact.from_json(text)
}

pub fn (artifact &ScalerArtifact) n_features() int {
	return artifact.n_features
}

pub fn (artifact &ScalerArtifact) kind() ScalerKind {
	return artifact.kind
}

// transform applies the loaded scaler identically to the original estimator.
pub fn (artifact &ScalerArtifact) transform(data [][]f64) ![][]f64 {
	if data.len == 0 {
		return errors.error('transform data must not be empty', .einval)
	}
	mut result := [][]f64{len: data.len}
	for i, row in data {
		if row.len != artifact.n_features {
			return errors.error('transform rows must have ${artifact.n_features} features', .einval)
		}
		mut output := []f64{len: artifact.n_features}
		for j, value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return errors.error('transform features must be finite', .einval)
			}
			if artifact.kind == .standard {
				output[j] = (value - artifact.mean_[j]) / artifact.std_[j]
			} else {
				scaled := (value - artifact.min_[j]) / artifact.data_range_[j]
				output[j] = scaled * (artifact.feature_max - artifact.feature_min) +
					artifact.feature_min
			}
			if math.is_nan(output[j]) || math.is_inf(output[j], 0) {
				return errors.error('transform produced a non-finite value', .efailed)
			}
		}
		result[i] = output
	}
	return result
}
