module preprocessing

import json2
import math
import os
import rand
import strings
import vsl.errors

const scaler_artifact_schema = 'vsl.preprocessing.scaler'
const scaler_artifact_version = 1
const scaler_artifact_max_size = 16 * 1024 * 1024
const scaler_artifact_read_buffer_size = 16 * 1024
const scaler_artifact_fields = ['schema', 'version', 'kind', 'n_features', 'mean_', 'std_', 'min_',
	'max_', 'data_range_', 'feature_min', 'feature_max']

// ScalerKind identifies the estimator that produced a scaler artifact.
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
			if value <= 0.0 {
				return errors.error('standard scaler artifact has a non-positive scale', .einval)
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
			return errors.error('min-max artifact must be finite', .einval)
		}
		if math.is_nan(raw.feature_min) || math.is_inf(raw.feature_min, 0)
			|| math.is_nan(raw.feature_max) || math.is_inf(raw.feature_max, 0) {
			return errors.error('min-max artifact range must be finite', .einval)
		}
		if raw.feature_max <= raw.feature_min {
			return errors.error('min-max artifact feature_max must exceed feature_min', .einval)
		}
		for value in raw.data_range_ {
			if value <= 0.0 {
				return errors.error('min-max artifact has a non-positive range', .einval)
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
	// Encode all fields explicitly: json2's `omitempty` would drop the empty
	// state arrays, but strict loading requires the full field set.
	text := json2.encode({
		'schema':      json2.Any(raw.schema)
		'version':     json2.Any(raw.version)
		'kind':        json2.Any(raw.kind)
		'n_features':  json2.Any(raw.n_features)
		'mean_':       json2.Any(raw.mean_)
		'std_':        json2.Any(raw.std_)
		'min_':        json2.Any(raw.min_)
		'max_':        json2.Any(raw.max_)
		'data_range_': json2.Any(raw.data_range_)
		'feature_min': json2.Any(raw.feature_min)
		'feature_max': json2.Any(raw.feature_max)
	}, prettify: true)
	validate_scaler_artifact_size(u64(text.len))!
	validate_scaler_destination(path)!
	temp_dir := os.join_path(os.dir(path), '.vsl-scaler-${rand.ulid()}')
	os.mkdir(temp_dir) or {
		return errors.error('cannot create temporary scaler artifact: ${err.msg()}', .efailed)
	}
	defer {
		os.rmdir_all(temp_dir) or {
			eprintln('cannot remove temporary scaler artifact directory `${temp_dir}`: ${err.msg()}')
		}
	}
	temp_path := os.join_path(temp_dir, 'artifact.json')
	mut temp_file := os.create(temp_path) or {
		return errors.error('cannot create temporary scaler artifact: ${err.msg()}', .efailed)
	}
	defer {
		temp_file.close()
	}
	bytes_written := temp_file.write_string(text) or {
		return errors.error('cannot write temporary scaler artifact: ${err.msg()}', .efailed)
	}
	if bytes_written != text.len {
		return errors.error('cannot write complete temporary scaler artifact', .efailed)
	}
	temp_file.flush()
	temp_file.close()
	written_text := os.read_file(temp_path) or {
		return errors.error('cannot verify temporary scaler artifact: ${err.msg()}', .efailed)
	}
	if written_text != text {
		return errors.error('temporary scaler artifact failed verification', .efailed)
	}
	replace_scaler_artifact(temp_path, path)!
}

fn validate_scaler_destination(path string) ! {
	if !os.exists(path) {
		return
	}
	file_stat := os.stat(path) or {
		return errors.error('cannot inspect scaler artifact destination: ${err.msg()}', .efailed)
	}
	if file_stat.get_filetype() != .regular {
		return errors.error('scaler artifact destination must be a regular file', .einval)
	}
}

fn replace_scaler_artifact(source string, destination string) ! {
	$if windows {
		replace_scaler_artifact_windows(source, destination)!
	} $else {
		os.rename_dir(source, destination) or {
			return errors.error('cannot replace scaler artifact: ${err.msg()}', .efailed)
		}
	}
}

fn read_scaler_artifact(path string) !string {
	file_stat := os.stat(path) or {
		return errors.error('cannot inspect scaler artifact: ${err.msg()}', .efailed)
	}
	if file_stat.get_filetype() != .regular {
		return errors.error('scaler artifact must be a regular file', .einval)
	}
	validate_scaler_artifact_size(file_stat.size)!
	initial_capacity := if file_stat.size < u64(scaler_artifact_read_buffer_size) {
		int(file_stat.size)
	} else {
		scaler_artifact_read_buffer_size
	}
	mut file := os.open_file(path, 'rb') or {
		return errors.error('cannot read scaler artifact: ${err.msg()}', .efailed)
	}
	defer {
		file.close()
	}
	mut text := strings.new_builder(initial_capacity)
	mut total_size := u64(0)
	mut buffer := []u8{len: scaler_artifact_read_buffer_size}
	for {
		bytes_read := file.read(mut buffer) or {
			if err is os.Eof {
				break
			}
			return errors.error('cannot read scaler artifact: ${err.msg()}', .efailed)
		}
		if bytes_read == 0 {
			break
		}
		total_size += u64(bytes_read)
		validate_scaler_artifact_size(total_size)!
		text.write(buffer[..bytes_read])!
	}
	return text.str()
}

fn validate_scaler_artifact_size(size u64) ! {
	if size > u64(scaler_artifact_max_size) {
		return errors.error('scaler artifact exceeds the ${scaler_artifact_max_size}-byte maximum',
			.einval)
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

// from_json parses and validates a scaler artifact. JSON is treated as data
// only; extra, missing and wrongly typed fields are rejected.
pub fn ScalerArtifact.from_json(text string) !ScalerArtifact {
	if text.len == 0 {
		return errors.error('scaler artifact text must not be empty', .einval)
	}
	validate_scaler_artifact_size(u64(text.len))!
	fields := json2.decode[map[string]json2.Any](text, json2.DecoderOptions{
		strict: true
	}) or {
		return errors.error('invalid scaler artifact JSON: ${err.msg()}', .einval)
	}
	if fields.len != scaler_artifact_fields.len {
		return errors.error('scaler artifact has an invalid field set', .einval)
	}
	for field in scaler_artifact_fields {
		if field !in fields {
			return errors.error('scaler artifact is missing `${field}`', .einval)
		}
	}
	for field in fields.keys() {
		if field !in scaler_artifact_fields {
			return errors.error('scaler artifact contains unsupported field `${field}`', .einval)
		}
	}

	raw := ScalerJSONArtifact{
		schema:      scaler_json_string(fields, 'schema')!
		version:     int(scaler_json_int(fields, 'version')!)
		kind:        scaler_json_string(fields, 'kind')!
		n_features:  int(scaler_json_int(fields, 'n_features')!)
		mean_:       scaler_json_array(fields, 'mean_')!
		std_:        scaler_json_array(fields, 'std_')!
		min_:        scaler_json_array(fields, 'min_')!
		max_:        scaler_json_array(fields, 'max_')!
		data_range_: scaler_json_array(fields, 'data_range_')!
		feature_min: scaler_json_number(fields, 'feature_min')!
		feature_max: scaler_json_number(fields, 'feature_max')!
	}
	return validate_scaler_artifact(raw)
}

fn scaler_json_string(fields map[string]json2.Any, name string) !string {
	value := fields[name] or {
		return errors.error('scaler artifact is missing `${name}`', .einval)
	}
	if value !is string {
		return errors.error('scaler artifact `${name}` must be a string', .einval)
	}
	return value as string
}

fn scaler_json_number(fields map[string]json2.Any, name string) !f64 {
	value := fields[name] or {
		return errors.error('scaler artifact is missing `${name}`', .einval)
	}
	return scaler_json_number_value(value, name)
}

fn scaler_json_number_value(value json2.Any, name string) !f64 {
	if value !is f64 {
		return errors.error('scaler artifact `${name}` must be a number', .einval)
	}
	number := value as f64
	if math.is_nan(number) || math.is_inf(number, 0) {
		return errors.error('scaler artifact `${name}` must be finite', .einval)
	}
	return number
}

fn scaler_json_int(fields map[string]json2.Any, name string) !f64 {
	number := scaler_json_number(fields, name)!
	if math.floor(number) != number {
		return errors.error('scaler artifact `${name}` must be an integer', .einval)
	}
	return number
}

fn scaler_json_array(fields map[string]json2.Any, name string) ![]f64 {
	value := fields[name] or {
		return errors.error('scaler artifact is missing `${name}`', .einval)
	}
	if value !is []json2.Any {
		return errors.error('scaler artifact `${name}` must be an array', .einval)
	}
	items := value as []json2.Any
	mut values := []f64{cap: items.len}
	for index, item in items {
		values << scaler_json_number_value(item, '${name}[${index}]')!
	}
	return values
}

// load_scaler_artifact reads a validated scaler artifact from a regular file.
pub fn load_scaler_artifact(path string) !ScalerArtifact {
	text := read_scaler_artifact(path)!
	return ScalerArtifact.from_json(text)
}

// n_features returns the feature count expected by the loaded scaler.
pub fn (artifact &ScalerArtifact) n_features() int {
	return artifact.n_features
}

// kind returns the estimator kind that produced the artifact.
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
