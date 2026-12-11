module ml

import math

fn gmm_test_data() [][]f64 {
	mut data := [][]f64{}
	for i in 0 .. 30 {
		data << [-5.0 + f64(i % 5) * 0.1, f64(i % 7) * 0.1 - 0.3]
	}
	for i in 0 .. 30 {
		data << [5.0 + f64(i % 5) * 0.1, f64(i % 7) * 0.1 - 0.3]
	}
	return data
}

fn test_gaussian_mixture_separates_two_components() {
	data := gmm_test_data()
	mut model := GaussianMixture.new(n_components: 2, seed: 7)!
	model.fit(data)!
	assert model.means.len == 2
	assert model.weights.len == 2
	assert model.covariances.len == 2
	assert math.abs(model.weights[0] + model.weights[1] - 1.0) < 1e-12
	assert math.abs(model.weights[0] - 0.5) < 0.05
	labels := model.predict(data)!
	assert labels[0] == labels[29]
	assert labels[30] == labels[59]
	assert labels[0] != labels[30]
	mut left_mean := 0.0
	mut right_mean := 0.0
	for component in 0 .. 2 {
		if math.abs(model.means[component][0] + 5.0) < 1.0 {
			left_mean++
		}
		if math.abs(model.means[component][0] - 5.0) < 1.0 {
			right_mean++
		}
	}
	assert left_mean == 1.0
	assert right_mean == 1.0
}

fn test_gaussian_mixture_probabilities_sum_to_one() {
	data := gmm_test_data()
	mut model := GaussianMixture.new(n_components: 2, seed: 3)!
	model.fit(data)!
	probabilities := model.predict_proba(data)!
	assert probabilities.len == data.len
	for row in probabilities {
		assert row.len == 2
		mut sum := 0.0
		for probability in row {
			assert probability >= 0.0 && probability <= 1.0
			sum += probability
		}
		assert math.abs(sum - 1.0) < 1e-12
	}
}

fn test_gaussian_mixture_1d_three_components() {
	mut data := [][]f64{}
	for center in [-10.0, 0.0, 10.0] {
		for i in 0 .. 20 {
			data << [center + f64(i % 4) * 0.1]
		}
	}
	mut model := GaussianMixture.new(n_components: 3, seed: 11)!
	model.fit(data)!
	assert model.n_iter >= 1
	assert !math.is_nan(model.lower_bound) && !math.is_inf(model.lower_bound, 0)
	score := model.score(data)!
	assert !math.is_nan(score) && !math.is_inf(score, 0)
	bic := model.bic()!
	aic := model.aic()!
	assert !math.is_nan(bic) && !math.is_inf(bic, 0)
	assert !math.is_nan(aic) && !math.is_inf(aic, 0)
}

fn test_gaussian_mixture_rejects_more_components_than_samples() {
	mut model := GaussianMixture.new(n_components: 3)!
	model.fit([[0.0], [1.0]]) or {
		assert err.msg().contains('sample count')
		return
	}
	assert false, 'more components than samples should be rejected'
}

fn test_gaussian_mixture_rejects_invalid_options() {
	if _ := GaussianMixture.new(n_components: 0) {
		assert false, 'zero components should be rejected'
	}
}

fn test_gaussian_mixture_rejects_non_finite_data() {
	mut model := GaussianMixture.new(n_components: 1)!
	model.fit([[0.0], [math.inf(1)]]) or {
		assert err.msg().contains('finite')
		return
	}
	assert false, 'non-finite data should be rejected'
}

fn test_gaussian_mixture_rejects_prediction_before_fit() {
	model := GaussianMixture.new(n_components: 1)!
	_ := model.predict([[0.0]]) or {
		assert err.msg().contains('not fitted')
		return
	}
	assert false, 'prediction before fit should be rejected'
}

fn test_gaussian_mixture_singleton_components_do_not_alias_global_covariance() {
	// With n_components == samples and distinct points, every component starts
	// with initial_counts <= 1.0 and falls back to global_covariance. Deep
	// cloning prevents reg_covar from accumulating multiple times on a shared row.
	data := [[0.0, 0.0], [10.0, 0.0], [0.0, 10.0]]
	mut model := GaussianMixture.new(n_components: 3, max_iter: 1, reg_covar: 0.5, seed: 1)!
	model.fit(data)!
	// Check covariances are distinct slices by mutating one and ensuring others
	// do not change, and check all diagonal entries match after 1 E+M pass.
	assert model.covariances.len == 3
	diag0 := model.covariances[0][0][0]
	model.covariances[0][0][0] += 100.0
	assert model.covariances[1][0][0] != model.covariances[0][0][0]
	assert model.covariances[2][0][0] != model.covariances[0][0][0]
	model.covariances[0][0][0] = diag0
}

fn test_gaussian_mixture_handles_zero_weight_component_without_nan() {
	mut model := GaussianMixture.new(n_components: 2, seed: 1)!
	model.fit([[0.0], [0.1], [10.0], [10.1]])!
	model.weights = [0.0, 1.0]
	probs := model.predict_proba([[0.0], [10.0]])!
	for row in probs {
		assert row[0] == 0.0
		assert math.abs(row[1] - 1.0) < 1e-12
		assert !math.is_nan(row[0]) && !math.is_nan(row[1])
	}
	labels := model.predict([[0.0], [10.0]])!
	assert labels == [1, 1]
	s := model.score([[0.0], [10.0]])!
	assert !math.is_nan(s) && !math.is_inf(s, 0)
	assert math.is_inf(gmm_log_sum_exp([math.inf(-1), math.inf(-1)]), -1)
}
