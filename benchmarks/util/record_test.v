module util

import math

fn test_record_json_has_prefix_free_object_with_escaped_strings() {
	mut r := new_record('suite', 'case"1', 'vsl')
	r.set_num('median_ms', 1.5)
	r.set_num('bad', math.nan())
	r.set_vec('check_x', [1.0, 2.0])
	line := r.to_json()
	assert line.starts_with('{')
	assert line.ends_with('}')
	assert line.contains('"case":"case\\"1"')
	assert line.contains('"bad":null')
	assert line.contains('"check_x":[1.000000000000e+00,2.000000000000e+00]')
}

fn test_skipped_record_carries_reason() {
	r := skipped_record('cuda', 'gemm', 'vsl-cuda', 'no GPU')
	assert r.strs['status'] == 'skipped'
	assert r.strs['skip_reason'] == 'no GPU'
}

fn test_summarize_samples_computes_median_and_spread() {
	stats := summarize_samples([3.0, 1.0, 2.0, 4.0])
	assert stats.median == 2.5
	assert stats.min == 1.0
	assert stats.max == 4.0
	assert stats.mean == 2.5
	assert stats.stddev > 1.1 && stats.stddev < 1.2
}
