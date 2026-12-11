module ml

import math
import os

const valid_pca_artifact_json = '{"schema":"vsl.ml.model","version":1,"model":"pca","n_components":1,"n_samples":2,"n_features":2,"mean":[0.5,0.5],"components":[[1.0,0.0]],"explained_variance":[1.0],"explained_variance_ratio":[1.0]}'

fn fitted_pca_for_artifact() !&PCA {
	mut model := PCA.new(2)!
	model.fit([
		[1.0, 2.0, 0.5],
		[2.0, 1.0, 1.5],
		[0.0, 3.0, 2.0],
		[3.0, 2.5, -0.5],
	])!
	return model
}

fn test_pca_artifact_round_trip() {
	model := fitted_pca_for_artifact()!
	path := os.join_path(os.vtmp_dir(), 'vsl_pca_artifact_round_trip.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		assert false, 'save failed: ${err}'
		return
	}
	artifact := load_pca_artifact(path) or {
		assert false, 'load failed: ${err}'
		return
	}
	assert artifact.version == 1
	assert artifact.model == 'pca'
	assert artifact.n_components == model.n_components
	assert artifact.n_features == model.n_features
	assert artifact.mean == model.mean
	assert artifact.components == model.components
}

fn test_pca_artifact_transform_matches_pca() {
	model := fitted_pca_for_artifact()!
	path := os.join_path(os.vtmp_dir(), 'vsl_pca_artifact_transform.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path)!
	artifact := load_pca_artifact(path)!
	samples := [[1.0, 2.0, 0.5], [-1.0, 0.5, 2.0]]
	projected := artifact.transform(samples)!
	expected := model.transform(samples)!
	for sample in 0 .. samples.len {
		for component in 0 .. artifact.n_components {
			assert math.abs(projected[sample][component] - expected[sample][component]) < 1e-12
		}
	}
}

fn test_pca_artifact_rejects_missing_field() {
	text := valid_pca_artifact_json.replace(',"explained_variance_ratio":[1.0]', '')
	PcaArtifact.from_json(text) or {
		assert err.msg().contains('missing')
		return
	}
	assert false, 'artifact without a field should be rejected'
}

fn test_pca_artifact_rejects_unknown_field() {
	text := valid_pca_artifact_json.replace('"n_samples":2,', '"n_samples":2,"extra":1,')
	PcaArtifact.from_json(text) or {
		assert err.msg().contains('unsupported field')
		return
	}
	assert false, 'artifact with an extra field should be rejected'
}

fn test_pca_artifact_rejects_wrong_model() {
	text := valid_pca_artifact_json.replace('"model":"pca"', '"model":"linear_regression"')
	PcaArtifact.from_json(text) or {
		assert err.msg().contains('PCA')
		return
	}
	assert false, 'artifact for another model should be rejected'
}

fn test_pca_artifact_rejects_shape_mismatch() {
	text := valid_pca_artifact_json.replace('"components":[[1.0,0.0]]',
		'"components":[[1.0,0.0],[0.0,1.0]]')
	PcaArtifact.from_json(text) or {
		assert err.msg().contains('component count')
		return
	}
	assert false, 'component count mismatch should be rejected'
}

fn test_pca_artifact_requires_fitted_model() {
	mut model := PCA.new(1)!
	path := os.join_path(os.vtmp_dir(), 'vsl_pca_artifact_unfitted.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		assert err.msg().contains('fitted')
		return
	}
	assert false, 'saving an unfitted model should be rejected'
}

fn test_pca_artifact_transform_validates_input() {
	artifact := PcaArtifact.from_json(valid_pca_artifact_json)!
	artifact.transform([[1.0]]) or {
		assert err.msg().contains('features')
		return
	}
	assert false, 'wrong feature count should be rejected'
}

fn test_pca_artifact_rejects_non_finite_component() {
	text := valid_pca_artifact_json.replace('"components":[[1.0,0.0]]',
		'"components":[[1.0,0.0]]').replace('"mean":[0.5,0.5]', '"mean":[0.5,1e999]')
	PcaArtifact.from_json(text) or {
		return
	}
	assert false, 'non-finite values should be rejected'
}
