module ml

import math
import vsl.la

// Tests for the contiguous-buffer fast paths of Kmeans, LogReg Newton and PCA.
// Each is compared against a straightforward reference implementation.

struct FastPathRng {
mut:
	state u64 = 20261201
}

fn (mut g FastPathRng) uniform() f64 {
	g.state += 0x9e3779b97f4a7c15
	mut z := g.state
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ^ (z >> 27)) * 0x94d049bb133111eb
	z = z ^ (z >> 31)
	return f64(z >> 11) / 9007199254740992.0 * 2.0 - 1.0
}

fn fast_path_matrix(mut g FastPathRng, n int, d int) [][]f64 {
	mut x := [][]f64{len: n, init: []f64{len: d}}
	for i in 0 .. n {
		for j in 0 .. d {
			x[i][j] = g.uniform() + f64(i % 3)
		}
	}
	return x
}

// reference_lloyd runs `iterations` Lloyd steps with naive loops and the same
// tie and empty-cluster rules as Kmeans.
fn reference_lloyd(x [][]f64, init [][]f64, iterations int) ([][]f64, []int) {
	k := init.len
	d := x[0].len
	mut centroids := init.map(it.clone())
	mut classes := []int{len: x.len}
	for _ in 0 .. iterations {
		for i, row in x {
			mut best := math.max_f64
			mut closest := 0
			for c in 0 .. k {
				mut dist := 0.0
				for f in 0 .. d {
					delta := row[f] - centroids[c][f]
					dist += delta * delta
				}
				if dist < best {
					best = dist
					closest = c
				}
			}
			classes[i] = closest
		}
		mut sums := [][]f64{len: k, init: []f64{len: d}}
		mut counts := []int{len: k}
		for i, row in x {
			for f in 0 .. d {
				sums[classes[i]][f] += row[f]
			}
			counts[classes[i]]++
		}
		for c in 0 .. k {
			if counts[c] == 0 {
				continue
			}
			for f in 0 .. d {
				centroids[c][f] = sums[c][f] / f64(counts[c])
			}
		}
	}
	return centroids, classes
}

fn test_kmeans_fast_assignment_matches_reference_for_many_cluster_counts() {
	mut g := FastPathRng{}
	x := fast_path_matrix(mut g, 60, 3)
	// 1: single cluster; 2,3: below the unrolled width; 4,5,9: unrolled + remainder.
	for k in [1, 2, 3, 4, 5, 9] {
		init := [][]f64{len: k, init: x[index * 7].clone()}
		mut data := Data.from_raw_x(x)!
		mut model := Kmeans.new_checked(mut data, k, 'fast_${k}')!
		model.set_centroids(init)
		model.train(TrainConfig{ epochs: 6 })
		ref_centroids, _ := reference_lloyd(x, init, 6)
		for c in 0 .. k {
			for f in 0 .. 3 {
				assert math.abs(model.centroids[c][f] - ref_centroids[c][f]) < 1e-12
			}
		}
		model.find_closest_centroids()
		mut manual := 0.0
		for i, row in x {
			for f in 0 .. 3 {
				delta := row[f] - model.centroids[model.classes[i]][f]
				manual += delta * delta
			}
		}
		assert math.abs(model.inertia() - manual) < 1e-9
	}
}

fn test_kmeans_early_stop_matches_full_run_and_counts_iterations() {
	mut g := FastPathRng{}
	x := fast_path_matrix(mut g, 40, 2)
	init := [][]f64{len: 3, init: x[index].clone()}
	mut data := Data.from_raw_x(x)!
	mut stopping := Kmeans.new_checked(mut data, 3, 'early')!
	stopping.set_centroids(init)
	stopping.train(TrainConfig{ epochs: 200, tol_norm_change: 1e-12 })
	assert stopping.nb_iter < 200
	mut data2 := Data.from_raw_x(x)!
	mut full := Kmeans.new_checked(mut data2, 3, 'full')!
	full.set_centroids(init)
	full.train(TrainConfig{ epochs: 200 })
	assert full.nb_iter == 200
	for c in 0 .. 3 {
		for f in 0 .. 2 {
			assert stopping.centroids[c][f] == full.centroids[c][f]
		}
	}
}

fn test_kmeans_k_equals_n_has_zero_inertia() {
	x := [[0.0, 0.0], [5.0, 5.0], [10.0, 0.0], [0.0, 10.0]]
	mut data := Data.from_raw_x(x)!
	mut model := Kmeans.new_checked(mut data, 4, 'k_eq_n')!
	model.set_centroids(x)
	model.train(TrainConfig{ epochs: 10, tol_norm_change: 1e-12 })
	model.find_closest_centroids()
	assert model.inertia() == 0.0
	assert model.classes == [0, 1, 2, 3]
}

fn test_kmeans_empty_cluster_keeps_previous_centroid() {
	x := [[0.0], [0.1], [0.2], [10.0]]
	mut data := Data.from_raw_x(x)!
	mut model := Kmeans.new_checked(mut data, 3, 'empty')!
	model.set_centroids([[0.0], [10.0], [1000.0]])
	model.train(TrainConfig{ epochs: 5 })
	assert model.centroids[2][0] == 1000.0
	assert model.nb_members[2] == 0
}

// reference_newton replays the original gradients() / hessian() based Newton loop.
fn reference_newton(mut model LogReg, epochs int, tolerance f64) {
	n := model.data.nb_features
	d, v, mut dm, mut hm := model.allocate_hessian()
	for _ in 0 .. epochs {
		dcdtheta, dcdb := model.gradients()
		mut d_mut := d.clone()
		mut v_mut := v.clone()
		w := model.hessian(mut d_mut, mut v_mut, mut dm, mut hm)
		mut h_full := la.Matrix.new[f64](n + 1, n + 1)
		for i in 0 .. n {
			for j in 0 .. n {
				h_full.set(i, j, hm.get(i, j))
			}
			h_full.set(i, n, v_mut[i])
			h_full.set(n, i, v_mut[i])
		}
		h_full.set(n, n, w)
		mut delta := []f64{len: n + 1}
		for i in 0 .. n {
			delta[i] = -dcdtheta[i]
		}
		delta[n] = -dcdb
		la.den_solve(mut delta, h_full, delta, false)
		theta := model.params.access_thetas()
		mut new_theta := []f64{len: n}
		for i in 0 .. n {
			new_theta[i] = theta[i] + delta[i]
		}
		model.params.set_thetas(new_theta)
		model.params.set_bias(model.params.get_bias() + delta[n])
		if la.vector_norm(delta) < tolerance {
			break
		}
	}
}

fn logreg_fast_fixture(mut g FastPathRng, n int, d int) ([][]f64, []f64) {
	mut x := [][]f64{len: n, init: []f64{len: d}}
	mut y := []f64{len: n}
	for i in 0 .. n {
		mut z := -0.2
		for j in 0 .. d {
			x[i][j] = g.uniform()
			z += x[i][j] * (f64(j % 3) - 1.0)
		}
		p := 1.0 / (1.0 + math.exp(-z))
		y[i] = if (g.uniform() + 1.0) / 2.0 < p { 1.0 } else { 0.0 }
	}
	return x, y
}

fn assert_newton_matches_reference(lambda f64, weights []f64) ! {
	mut g := FastPathRng{}
	x, y := logreg_fast_fixture(mut g, 120, 4)
	mut data_fast := Data.from_raw_xy_sep(x, y)!
	mut fast := LogReg.new(mut data_fast, 'newton_fast')
	mut data_ref := Data.from_raw_xy_sep(x, y)!
	mut reference := LogReg.new(mut data_ref, 'newton_ref')
	fast.params.set_lambda(lambda)
	reference.params.set_lambda(lambda)
	fast.train(LogRegTrainConfig{
		epochs:         30
		tolerance:      1e-12
		use_newton:     true
		sample_weights: weights
	})
	reference.set_sample_weights(weights)
	reference_newton(mut reference, 30, 1e-12)
	for j in 0 .. 4 {
		assert math.abs(fast.params.get_theta(j) - reference.params.get_theta(j)) < 1e-9
	}
	assert math.abs(fast.params.get_bias() - reference.params.get_bias()) < 1e-9
}

fn test_logreg_newton_fast_path_matches_reference_loop() ! {
	assert_newton_matches_reference(0.0, [])!
}

fn test_logreg_newton_fast_path_matches_reference_with_ridge() ! {
	assert_newton_matches_reference(0.5, [])!
}

fn test_logreg_newton_fast_path_matches_reference_with_weights() ! {
	mut weights := []f64{len: 120}
	for i in 0 .. 120 {
		weights[i] = 0.5 + f64(i % 4)
	}
	assert_newton_matches_reference(0.0, weights)!
	assert_newton_matches_reference(0.25, weights)!
}

fn test_logreg_newton_converges_to_zero_gradient() {
	mut g := FastPathRng{}
	x, y := logreg_fast_fixture(mut g, 200, 5)
	mut data := Data.from_raw_xy_sep(x, y)!
	mut model := LogReg.new(mut data, 'newton_grad')
	model.train(LogRegTrainConfig{ epochs: 50, tolerance: 1e-12, use_newton: true })
	grad, grad_b := model.gradients()
	mut norm := grad_b * grad_b
	for v in grad {
		norm += v * v
	}
	assert math.sqrt(norm) < 1e-8
}

fn test_logreg_newton_separable_data_matches_reference_without_diverging_silently() {
	x := [[-3.0], [-2.0], [-1.0], [1.0], [2.0], [3.0]]
	y := [0.0, 0.0, 0.0, 1.0, 1.0, 1.0]
	mut data_fast := Data.from_raw_xy_sep(x, y)!
	mut fast := LogReg.new(mut data_fast, 'sep_fast')
	mut data_ref := Data.from_raw_xy_sep(x, y)!
	mut reference := LogReg.new(mut data_ref, 'sep_ref')
	fast.train(LogRegTrainConfig{ epochs: 6, tolerance: 1e-12, use_newton: true })
	reference_newton(mut reference, 6, 1e-12)
	// Separable data has no finite optimum: the weight keeps growing in the
	// direction that separates the classes, identically on both paths.
	assert fast.params.get_theta(0) > 1.0
	assert math.abs(fast.params.get_theta(0) - reference.params.get_theta(0)) < 1e-8 * math.max(1.0, math.abs(reference.params.get_theta(0)))
	assert fast.predict([3.0]) > 0.9
	assert fast.predict([-3.0]) < 0.1
}

fn test_pca_rank_deficient_columns() {
	mut g := FastPathRng{}
	mut x := [][]f64{len: 50, init: []f64{len: 3}}
	for i in 0 .. 50 {
		a := g.uniform()
		x[i][0] = a
		x[i][1] = 2.0 * a
		x[i][2] = 7.0
	}
	mut model := PCA.new(3)!
	model.fit(x)!
	mut mean_a := 0.0
	for row in x {
		mean_a += row[0]
	}
	mean_a /= 50.0
	mut var_a := 0.0
	for row in x {
		var_a += (row[0] - mean_a) * (row[0] - mean_a)
	}
	var_a /= 49.0
	assert math.abs(model.explained_variance[0] - 5.0 * var_a) < 1e-12
	assert model.explained_variance[1] < 1e-12
	assert model.explained_variance[2] < 1e-12
	assert math.abs(model.mean[2] - 7.0) < 1e-12
	// leading axis is (1, 2, 0) / sqrt(5) up to the deterministic sign
	assert math.abs(math.abs(model.components[0][0]) - 1.0 / math.sqrt(5.0)) < 1e-9
	assert math.abs(math.abs(model.components[0][1]) - 2.0 / math.sqrt(5.0)) < 1e-9
}

fn test_pca_covariance_trace_matches_naive_computation() {
	mut g := FastPathRng{}
	x := fast_path_matrix(mut g, 80, 6)
	mut model := PCA.new(6)!
	model.fit(x)!
	mut trace := 0.0
	for j in 0 .. 6 {
		mut mean := 0.0
		for row in x {
			mean += row[j]
		}
		mean /= 80.0
		for row in x {
			trace += (row[j] - mean) * (row[j] - mean) / 79.0
		}
	}
	mut total := 0.0
	for v in model.explained_variance {
		total += v
	}
	assert math.abs(total - trace) < 1e-10 * trace
}
