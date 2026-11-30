module preprocessing

import math
import os

fn artifact_json(kind string, version int, n int, values string) string {
	// Always include all fields: strict artifact loading requires the complete
	// field set, even when a state array is empty.
	return '{"schema":"vsl.preprocessing.scaler","version":${version},"kind":"${kind}",' +
		'"n_features":${n},${values},"min_":[],"max_":[],"data_range_":[],' +
		'"feature_min":0.0,"feature_max":1.0}'
}

fn standard_artifact_json() string {
	return artifact_json('standard', 1, 1, '"mean_":[0.0],"std_":[1.0]')
}

fn minmax_artifact_json(data_range string) string {
	return '{"schema":"vsl.preprocessing.scaler","version":1,"kind":"minmax",' +
		'"n_features":1,"mean_":[],"std_":[],"min_":[0.0],"max_":[1.0],' +
		'"data_range_":[${data_range}],"feature_min":0.0,"feature_max":1.0}'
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

fn test_scaler_artifact_rejects_unsupported_version() {
	text := artifact_json('standard', 2, 1, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('unsupported preprocessing artifact version')
		return
	}
	assert false, 'expected an unsupported version to be rejected'
}

fn test_scaler_artifact_rejects_unknown_kind() {
	text := artifact_json('other', 1, 1, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('unrecognized scaler kind')
		return
	}
	assert false, 'expected an unknown kind to be rejected'
}

fn test_scaler_artifact_rejects_zero_scale() {
	text := artifact_json('standard', 1, 1, '"mean_":[0.0],"std_":[0.0]')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('non-positive scale')
		return
	}
	assert false, 'expected a zero scale to be rejected'
}

fn test_scaler_artifact_rejects_negative_scale() {
	text := artifact_json('standard', 1, 1, '"mean_":[0.0],"std_":[-1.0]')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('non-positive scale')
		return
	}
	assert false, 'expected a negative scale to be rejected'
}

fn test_scaler_artifact_rejects_zero_range() {
	text := minmax_artifact_json('0.0')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('non-positive range')
		return
	}
	assert false, 'expected a zero data range to be rejected'
}

fn test_scaler_artifact_rejects_negative_range() {
	text := minmax_artifact_json('-2.0')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('non-positive range')
		return
	}
	assert false, 'expected a negative data range to be rejected'
}

fn test_scaler_artifact_rejects_inverted_feature_range() {
	text := '{"schema":"vsl.preprocessing.scaler","version":1,"kind":"minmax",' +
		'"n_features":1,"mean_":[],"std_":[],"min_":[0.0],"max_":[1.0],' +
		'"data_range_":[1.0],"feature_min":1.0,"feature_max":1.0}'
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('feature_max must exceed feature_min')
		return
	}
	assert false, 'expected feature_max <= feature_min to be rejected'
}

fn test_scaler_artifact_rejects_length_mismatch() {
	text := artifact_json('standard', 1, 2, '"mean_":[0.0],"std_":[1.0]')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('malformed state')
		return
	}
	assert false, 'expected a length mismatch to be rejected'
}

fn test_scaler_artifact_rejects_missing_field() {
	text := standard_artifact_json().replace(',"feature_max":1.0', '')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('invalid field set')
		return
	}
	assert false, 'expected a missing field to be rejected'
}

fn test_scaler_artifact_rejects_extra_field() {
	text := standard_artifact_json().replace('}', ',"extra":1}')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('invalid field set')
		return
	}
	assert false, 'expected an extra field to be rejected'
}

fn test_scaler_artifact_rejects_wrong_type() {
	text := standard_artifact_json().replace('"version":1', '"version":"1"')
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('must be a number')
		return
	}
	assert false, 'expected a wrongly typed field to be rejected'
}

fn test_scaler_artifact_rejects_oversized_text() {
	mut text := standard_artifact_json()
	text += ' '.repeat(scaler_artifact_max_size)
	ScalerArtifact.from_json(text) or {
		assert err.msg().contains('exceeds')
		return
	}
	assert false, 'expected an oversized payload to be rejected'
}

fn test_scaler_artifact_preserves_explicit_zeros() {
	text := '{"schema":"vsl.preprocessing.scaler","version":1,"kind":"minmax",' +
		'"n_features":1,"mean_":[],"std_":[],"min_":[0.0],"max_":[2.0],' +
		'"data_range_":[2.0],"feature_min":0.0,"feature_max":1.0}'
	artifact := ScalerArtifact.from_json(text)!
	assert artifact.feature_min == 0.0
	assert artifact.feature_max == 1.0
	assert math.abs(artifact.transform([[f64(1.0)]])![0][0] - 0.5) < 1e-12
}

fn test_scaler_artifact_transform_rejects_wrong_width() {
	artifact := ScalerArtifact.from_json(standard_artifact_json())!
	artifact.transform([[f64(1.0), 2.0]]) or {
		assert err.msg().contains('features')
		return
	}
	assert false, 'expected a wrong feature count to be rejected'
}

fn test_scaler_artifact_transform_rejects_non_finite() {
	artifact := ScalerArtifact.from_json(standard_artifact_json())!
	artifact.transform([[math.nan()]]) or {
		assert err.msg().contains('finite')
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

fn test_scaler_artifact_rejects_directory_source() {
	dir := os.join_path(os.vtmp_dir(), 'vsl_scaler_artifact_dir')
	os.mkdir_all(dir) or {}
	defer {
		os.rmdir_all(dir) or {}
	}
	load_scaler_artifact(dir) or {
		assert err.msg().contains('regular file')
		return
	}
	assert false, 'expected a directory source to be rejected'
}

fn test_scaler_artifact_rejects_directory_destination() {
	dir := os.join_path(os.vtmp_dir(), 'vsl_scaler_artifact_dest_dir')
	os.mkdir_all(dir) or {}
	defer {
		os.rmdir_all(dir) or {}
	}
	mut scaler := StandardScaler.new()
	scaler.fit([[f64(1.0)], [f64(2.0)]])!
	scaler.save_json(dir) or {
		assert err.msg().contains('regular file')
		return
	}
	assert false, 'expected a directory destination to be rejected'
}

fn test_scaler_artifact_rejects_unfitted_scaler() {
	mut scaler := StandardScaler.new()
	path := os.join_path(os.vtmp_dir(), 'vsl_unfitted_scaler_artifact.json')
	defer {
		os.rm(path) or {}
	}
	scaler.save_json(path) or {
		assert err.msg().contains('must be fitted')
		return
	}
	assert false, 'expected an unfitted scaler to be rejected'
}
