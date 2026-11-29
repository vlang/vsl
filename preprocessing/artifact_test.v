module preprocessing

import math
import os

fn artifact_json(kind string, version int, n int, values string) string {
	return '{"schema":"vsl.preprocessing.scaler","version":${version},"kind":"${kind}",' +
		'"n_features":${n},${values},"feature_min":0.0,"feature_max":1.0}'
}

fn test_standard_scaler_artifact_round_trip() {
	mut scaler := StandardScaler.new()
	data := [[f64(1.0), 2.0], [3.0, 4.0], [5.0, 8.0]]
	scaler.fit(data) or {
		assert false, 'fit failed'
		return
	}
	path := os.join_path(os.vtmp_dir(), 'vsl_standard_scaler_artifact.json')
	defer {
		os.rm(path) or {}
	}
	scaler.save_json(path) or {
		assert false, 'save failed: ${err}'
		return
	}
	artifact := load_scaler_artifact(path) or {
		assert false, 'load failed: ${err}'
		return
	}
	assert artifact.kind() == .standard
	assert artifact.n_features() == 2
	original := scaler.transform(data) or {
		assert false, 'original transform failed'
		return
	}
	restored := artifact.transform(data) or {
		assert false, 'artifact transform failed: ${err}'
		return
	}
	for i in 0 .. data.len {
		for j in 0 .. data[i].len {
			assert math.abs(original[i][j] - restored[i][j]) < 1e-12
		}
	}
}

fn test_minmax_scaler_artifact_round_trip() {
	mut scaler := MinMaxScaler.new(-1.0, 1.0)
	data := [[f64(1.0), 10.0], [3.0, 20.0], [5.0, 40.0]]
	scaler.fit(data) or {
		assert false, 'fit failed'
		return
	}
	path := os.join_path(os.vtmp_dir(), 'vsl_minmax_scaler_artifact.json')
	defer {
		os.rm(path) or {}
	}
	scaler.save_json(path)!
	artifact := load_scaler_artifact(path)!
	assert artifact.kind() == .minmax
	original := scaler.transform(data)!
	restored := artifact.transform(data)!
	for i in 0 .. data.len {
		for j in 0 .. data[i].len {
			assert math.abs(original[i][j] - restored[i][j]) < 1e-12
			assert restored[i][j] >= -1.0 && restored[i][j] <= 1.0
		}
	}
}

fn test_scaler_artifact_rejects_bad_metadata() {
	unknown_version := artifact_json('standard', 2, 1, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(unknown_version) or {
		return
	}
	assert false, 'expected an unsupported version to be rejected'
	unknown_kind := artifact_json('other', 1, 1, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(unknown_kind) or {
		return
	}
	assert false, 'expected an unknown kind to be rejected'
}

fn test_scaler_artifact_rejects_malformed_state() {
	zero_scale := artifact_json('standard', 1, 1, '"mean_":[0.0],"std_":[0.0]')
	ScalerArtifact.from_json(zero_scale) or {
		return
	}
	assert false, 'expected a zero scale to be rejected'
	wrong_length := artifact_json('standard', 1, 2, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(wrong_length) or {
		return
	}
	assert false, 'expected a length mismatch to be rejected'
}

fn test_scaler_artifact_transform_validation() {
	json := artifact_json('standard', 1, 1, '"mean_":[1.0],"std_":[2.0]')
	artifact := ScalerArtifact.from_json(json)!
	assert math.abs(artifact.transform([[f64(3.0)]])![0][0] - 1.0) < 1e-12
	artifact.transform([[f64(1.0), 2.0]]) or {
		return
	}
	assert false, 'expected a wrong feature count to be rejected'
	artifact.transform([[math.nan()]]) or {
		return
	}
	assert false, 'expected non-finite features to be rejected'
}

fn test_scaler_artifact_rejects_missing_file() {
	load_scaler_artifact(os.join_path(os.vtmp_dir(), 'vsl_missing_scaler_artifact_9876.json')) or {
		return
	}
	assert false, 'expected a missing file to be rejected'
}
