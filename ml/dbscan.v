module ml

import math

// DbscanOptions configures density-based clustering.
pub struct DbscanOptions {
pub:
	// eps is the maximum Euclidean distance between two neighboring samples.
	eps f64
	// min_samples is the minimum neighborhood size of a core sample.
	min_samples int
}

// Dbscan performs density-based spatial clustering. Points in dense regions
// form clusters, points reachable only from a core point become border points,
// and all remaining points are labeled noise (-1).
pub struct Dbscan {
pub:
	eps         f64
	min_samples int
pub mut:
	// labels assigns a cluster index to every sample, or -1 for noise.
	labels []int
	// core_sample_indices lists the samples whose eps-neighborhood contains at
	// least min_samples samples (including themselves).
	core_sample_indices []int
}

// new returns an unfitted DBSCAN estimator.
pub fn Dbscan.new(options DbscanOptions) !&Dbscan {
	if math.is_nan(options.eps) || math.is_inf(options.eps, 0) || options.eps <= 0.0 {
		return error('ml.Dbscan: eps must be positive and finite')
	}
	if options.min_samples < 1 {
		return error('ml.Dbscan: min_samples must be positive')
	}
	return &Dbscan{
		eps:         options.eps
		min_samples: options.min_samples
	}
}

fn dbscan_check_data(data [][]f64) !int {
	if data.len == 0 {
		return error('ml.Dbscan: samples must not be empty')
	}
	features := data[0].len
	if features == 0 {
		return error('ml.Dbscan: samples must have at least one feature')
	}
	for row in data {
		if row.len != features {
			return error('ml.Dbscan: all samples must have the same number of features')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('ml.Dbscan: samples must contain only finite values')
			}
		}
	}
	return features
}

fn dbscan_region_query(data [][]f64, point int, squared_eps f64) []int {
	mut neighbors := []int{}
	reference := data[point]
	for index, candidate in data {
		mut distance := 0.0
		for feature in 0 .. reference.len {
			delta := reference[feature] - candidate[feature]
			distance += delta * delta
		}
		if distance <= squared_eps {
			neighbors << index
		}
	}
	return neighbors
}

// fit clusters data with the configured eps and min_samples. All samples must
// share one feature count and contain finite values. The region query is the
// straightforward O(n) scan per sample, so fitting is O(n^2) in the sample
// count.
pub fn (mut model Dbscan) fit(data [][]f64) ! {
	_ = dbscan_check_data(data) or {
		return err
	}
	n := data.len
	squared_eps := model.eps * model.eps
	mut labels := []int{len: n, init: -1}
	mut visited := []bool{len: n}
	mut core_samples := []int{}
	mut cluster := 0
	for point in 0 .. n {
		if visited[point] {
			continue
		}
		visited[point] = true
		neighbors := dbscan_region_query(data, point, squared_eps)
		if neighbors.len < model.min_samples {
			continue
		}
		core_samples << point
		labels[point] = cluster
		mut seeds := neighbors.clone()
		mut in_seeds := []bool{len: n}
		for seed in seeds {
			in_seeds[seed] = true
		}
		mut index := 0
		for index < seeds.len {
			candidate := seeds[index]
			index++
			if !visited[candidate] {
				visited[candidate] = true
				candidate_neighbors := dbscan_region_query(data, candidate, squared_eps)
				if candidate_neighbors.len >= model.min_samples {
					core_samples << candidate
					for neighbor in candidate_neighbors {
						if !in_seeds[neighbor] {
							seeds << neighbor
							in_seeds[neighbor] = true
						}
					}
				}
			}
			if labels[candidate] == -1 {
				labels[candidate] = cluster
			}
		}
		cluster++
	}
	model.labels = labels
	model.core_sample_indices = core_samples
}

// n_clusters returns the number of clusters found by the last fit, excluding
// noise.
pub fn (model &Dbscan) n_clusters() int {
	mut clusters := map[int]bool{}
	for label in model.labels {
		if label >= 0 {
			clusters[label] = true
		}
	}
	return clusters.len
}
