module ml

import math
import os

fn make_artifact_json(schema string, version int, model string, count int, weights string, bias f64) string {
	return '{"schema":"${schema}","version":${version},"model":"${model}",' +
		'"feature_count":${count},"degree":1,"lambda":0.0,"weights":${weights},"bias":${bias}}'
}

fn test_linear_artifact_round_trip() {
	mut data := Data.from_raw_xy_sep([[f64(1.0)], [2.0], [3.0], [4.0]], [f64(2.1), 3.9, 6.2, 8.1])!
	mut model := LinReg.new(mut data, 'linear')
	model.train()
	directory := os.vtmp_dir()
	path := os.join_path(directory, 'vsl_linear_artifact_round_trip.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		assert false, 'save failed: ${err}'
		return
	}
	artifact := load_linear_artifact(path) or {
		assert false, 'load failed: ${err}'
		return
	}
	assert artifact.version == 1
	assert artifact.model == 'linear_regression'
	assert artifact.n_features() == 1
	for x in [f64(0.5), 2.5, 10.0] {
		assert math.abs(artifact.predict([x])! - model.predict([x])) < 1e-12
	}
}

fn test_linear_artifact_predict_matches_linreg_summation_order() {
	json := make_artifact_json('vsl.ml.model', 1, 'linear_regression', 2, '[1e16, -1e16]', 1.0)
	artifact := LinearArtifact.from_json(json)!
	// LinReg.predict computes the dot product first, then adds the bias.
	assert math.abs(artifact.predict([1.0, 1.0])! - 1.0) < 1e-12
}

fn test_linear_artifact_round_trip_intercept_only() {
	mut data := Data.from_raw_xy([[f64(2.0)], [4.0]])!
	mut model := LinReg.new(mut data, 'linear')
	model.train_with_sample_weights([])!
	path := os.join_path(os.vtmp_dir(), 'vsl_linear_artifact_intercept_only.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		assert false, 'save failed: ${err}'
		return
	}
	artifact := load_linear_artifact(path) or {
		assert false, 'load failed: ${err}'
		return
	}
	assert artifact.n_features() == 0
	assert math.abs(artifact.predict([])! - 3.0) < 1e-12
}

fn test_linear_artifact_rejects_missing_bias() {
	json := '{"schema":"vsl.ml.model","version":1,"model":"linear_regression",' +
		'"feature_count":1,"degree":1,"lambda":0.0,"weights":[2.0]}'
	LinearArtifact.from_json(json) or {
		return
	}
	assert false, 'artifact without a bias key should be rejected'
}

fn test_linear_artifact_rejects_unknown_version() {
	json := make_artifact_json('vsl.ml.model', 2, 'linear_regression', 1, '[1.0]', 0.5)
	LinearArtifact.from_json(json) or {
		return
	}
	assert false, 'expected an unsupported version to be rejected'
}

fn test_linear_artifact_rejects_unknown_schema() {
	wrong_schema := make_artifact_json('other.schema', 1, 'linear_regression', 1, '[1.0]', 0.5)
	LinearArtifact.from_json(wrong_schema) or {
		return
	}
	assert false, 'expected an unknown schema to be rejected'
}

fn test_linear_artifact_rejects_unknown_model() {
	wrong_model := make_artifact_json('vsl.ml.model', 1, 'logistic_regression', 1, '[1.0]', 0.5)
	LinearArtifact.from_json(wrong_model) or {
		return
	}
	assert false, 'expected an unexpected model to be rejected'
}

fn test_linear_artifact_rejects_shape_mismatch() {
	json := make_artifact_json('vsl.ml.model', 1, 'linear_regression', 2, '[1.0]', 0.5)
	artifact := LinearArtifact.from_json(json) or {
		return
	}
	assert false, 'expected a weight-count mismatch to be rejected'
	_ = artifact
}

fn test_linear_artifact_predict_validates_input() {
	json := make_artifact_json('vsl.ml.model', 1, 'linear_regression', 1, '[2.0]', 1.0)
	artifact := LinearArtifact.from_json(json)!
	assert math.abs(artifact.predict([3.0])! - 7.0) < 1e-12
	artifact.predict([1.0, 2.0]) or {
		return
	}
	assert false, 'expected a wrong feature count to be rejected'
}

fn test_linear_artifact_rejects_empty_text() {
	LinearArtifact.from_json('') or {
		return
	}
	assert false, 'expected empty text to be rejected'
}

fn test_linear_artifact_rejects_missing_file() {
	load_linear_artifact(os.join_path(os.vtmp_dir(), 'vsl_missing_artifact_12345.json')) or {
		return
	}
	assert false, 'expected a missing file to be rejected'
}
