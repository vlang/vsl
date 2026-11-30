module util

import math
import os

// record_prefix marks machine-readable result lines in benchmark output. The
// aggregator benchmarks/run_matrix.py collects every line that starts with it.
pub const record_prefix = 'VSLBENCH '

// Record is one machine-readable benchmark result: string and numeric fields
// that are printed as a single JSON object on a line prefixed by record_prefix.
pub struct Record {
pub mut:
	strs map[string]string
	nums map[string]f64
	vecs map[string][]f64
}

// new_record creates a record identified by suite, case id and implementation name.
pub fn new_record(suite string, case_id string, implementation string) Record {
	mut r := Record{}
	r.strs['suite'] = suite
	r.strs['case'] = case_id
	r.strs['impl'] = implementation
	r.strs['status'] = 'ok'
	return r
}

// skipped_record creates a record that explains why a case was not measured.
pub fn skipped_record(suite string, case_id string, implementation string, reason string) Record {
	mut r := new_record(suite, case_id, implementation)
	r.strs['status'] = 'skipped'
	r.strs['skip_reason'] = reason
	return r
}

// set_str stores a string field.
pub fn (mut r Record) set_str(key string, value string) {
	r.strs[key] = value
}

// set_num stores a numeric field. Non-finite values are emitted as null.
pub fn (mut r Record) set_num(key string, value f64) {
	r.nums[key] = value
}

// set_vec stores a numeric vector field. Fields named check_* are compared between
// implementations by the aggregator; non-finite entries are emitted as null.
pub fn (mut r Record) set_vec(key string, values []f64) {
	r.vecs[key] = values.clone()
}

fn json_number(value f64) string {
	if math.is_nan(value) || math.is_inf(value, 0) {
		return 'null'
	}
	return '${value:.12e}'
}

// json_quote renders s as a JSON string literal.
fn json_quote(s string) string {
	mut out := []u8{cap: s.len + 2}
	out << `"`
	for c in s.bytes() {
		match c {
			`"` {
				out << `\\`
				out << `"`
			}
			`\\` {
				out << `\\`
				out << `\\`
			}
			`\n` {
				out << `\\`
				out << `n`
			}
			`\r` {
				out << `\\`
				out << `r`
			}
			`\t` {
				out << `\\`
				out << `t`
			}
			else {
				if c < 0x20 {
					out << `?`
				} else {
					out << c
				}
			}
		}
	}
	out << `"`
	return out.bytestr()
}

// to_json renders the record as one JSON object without newlines.
pub fn (r Record) to_json() string {
	mut parts := []string{}
	for key, value in r.strs {
		parts << '${json_quote(key)}:${json_quote(value)}'
	}
	for key, value in r.nums {
		parts << '${json_quote(key)}:${json_number(value)}'
	}
	for key, values in r.vecs {
		parts << '${json_quote(key)}:[' + values.map(json_number(it)).join(',') + ']'
	}
	return '{' + parts.join(',') + '}'
}

// emit prints the record on its own line, prefixed by record_prefix.
pub fn (r Record) emit() {
	println(record_prefix + r.to_json())
}

// SampleStats summarizes timing samples in milliseconds.
pub struct SampleStats {
pub:
	median f64
	mean   f64
	stddev f64
	min    f64
	max    f64
}

// summarize_samples computes median, mean, population standard deviation, min and max.
// An empty slice yields all zeros.
pub fn summarize_samples(samples []f64) SampleStats {
	if samples.len == 0 {
		return SampleStats{}
	}
	mut sorted := samples.clone()
	sorted.sort()
	mut total := 0.0
	for s in sorted {
		total += s
	}
	mean := total / f64(sorted.len)
	mut sq := 0.0
	for s in sorted {
		sq += (s - mean) * (s - mean)
	}
	mid := sorted.len / 2
	median := if sorted.len % 2 == 1 {
		sorted[mid]
	} else {
		(sorted[mid - 1] + sorted[mid]) / 2.0
	}
	return SampleStats{
		median: median
		mean:   mean
		stddev: math.sqrt(sq / f64(sorted.len))
		min:    sorted[0]
		max:    sorted[sorted.len - 1]
	}
}

// set_stats stores the standard timing fields (median_ms, mean_ms, stddev_ms, min_ms, max_ms).
pub fn (mut r Record) set_stats(stats SampleStats) {
	r.nums['median_ms'] = stats.median
	r.nums['mean_ms'] = stats.mean
	r.nums['stddev_ms'] = stats.stddev
	r.nums['min_ms'] = stats.min
	r.nums['max_ms'] = stats.max
}

// peak_rss_kib returns the process peak resident set size (VmHWM) in KiB, or 0 when
// /proc/self/status is unavailable.
pub fn peak_rss_kib() f64 {
	status := os.read_file('/proc/self/status') or { return 0.0 }
	for line in status.split_into_lines() {
		if line.starts_with('VmHWM:') {
			parts := line.fields()
			if parts.len >= 2 {
				return parts[1].f64()
			}
		}
	}
	return 0.0
}
