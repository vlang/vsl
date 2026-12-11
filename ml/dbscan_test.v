module ml

import math

fn dbscan_test_data() [][]f64 {
	return [
		[0.0, 0.0],
		[0.1, 0.0],
		[0.0, 0.1],
		[0.12, 0.05],
		[5.0, 5.0],
		[5.1, 5.0],
		[5.0, 5.1],
		[4.9, 5.05],
		[10.0, 10.0],
	]
}

fn test_dbscan_finds_two_clusters_and_noise() {
	mut model := Dbscan.new(eps: 0.3, min_samples: 3)!
	model.fit(dbscan_test_data())!
	assert model.labels.len == 9
	assert model.labels[0] >= 0
	assert model.labels[0] == model.labels[1]
	assert model.labels[0] == model.labels[2]
	assert model.labels[0] == model.labels[3]
	assert model.labels[4] >= 0
	assert model.labels[4] != model.labels[0]
	assert model.labels[4] == model.labels[5]
	assert model.labels[4] == model.labels[6]
	assert model.labels[4] == model.labels[7]
	assert model.labels[8] == -1
	assert model.n_clusters() == 2
	assert model.core_sample_indices.len == 8
}

fn test_dbscan_relabels_border_points_reached_later() {
	// The single point at x = 0.95 is visited first and stays noise until the
	// dense group on the right expands to it; it must then become a border point.
	data := [
		[0.95, 0.0],
		[1.0, 0.0],
		[1.02, 0.0],
		[1.0, 0.02],
		[1.0, -0.02],
	]
	mut model := Dbscan.new(eps: 0.1, min_samples: 3)!
	model.fit(data)!
	assert model.labels[0] >= 0
	assert model.labels[0] == model.labels[1]
	assert model.n_clusters() == 1
}

fn test_dbscan_every_point_noise_when_density_too_low() {
	data := [[0.0, 0.0], [10.0, 10.0], [20.0, 20.0]]
	mut model := Dbscan.new(eps: 1.0, min_samples: 2)!
	model.fit(data)!
	for label in model.labels {
		assert label == -1
	}
	assert model.n_clusters() == 0
	assert model.core_sample_indices.len == 0
}

fn test_dbscan_rejects_invalid_options() {
	if _ := Dbscan.new(eps: 0.0, min_samples: 2) {
		assert false, 'zero eps should be rejected'
	}
}

fn test_dbscan_rejects_non_positive_min_samples() {
	if _ := Dbscan.new(eps: 1.0, min_samples: 0) {
		assert false, 'zero min_samples should be rejected'
	}
}

fn test_dbscan_rejects_inconsistent_rows() {
	mut model := Dbscan.new(eps: 1.0, min_samples: 2)!
	model.fit([[0.0, 1.0], [0.0]]) or {
		assert err.msg().contains('same number of features')
		return
	}
	assert false, 'inconsistent rows should be rejected'
}

fn test_dbscan_rejects_non_finite_values() {
	mut model := Dbscan.new(eps: 1.0, min_samples: 2)!
	model.fit([[0.0, math.nan()]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'non-finite values should be rejected'
}
