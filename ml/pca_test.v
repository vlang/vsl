module ml

import math

fn pca_line_data() [][]f64 {
	return [[f64(1.0), 1.0], [2.0, 2.0], [3.0, 3.0], [4.0, 4.0]]
}

fn test_pca_fit_reference_values() {
	mut model := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(pca_line_data()) or {
		assert false, 'fit failed: ${err}'
		return
	}
	assert model.n_samples == 4
	assert model.n_features == 2
	assert model.mean == [f64(2.5), 2.5]
	assert math.abs(model.components[0][0] - 1.0 / math.sqrt(2.0)) < 1e-10
	assert math.abs(model.components[0][1] - 1.0 / math.sqrt(2.0)) < 1e-10
	assert math.abs(model.explained_variance[0] - 10.0 / 3.0) < 1e-9
	assert math.abs(model.explained_variance_ratio[0] - 1.0) < 1e-9
	assert math.abs(model.explained_variance_ratio[1]) < 1e-9
}

fn test_pca_transform_and_inverse_roundtrip() {
	mut model := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	data := pca_line_data()
	projected := model.fit_transform(data) or {
		assert false, 'fit_transform failed: ${err}'
		return
	}
	assert projected.len == 4
	assert projected[0].len == 2
	assert math.abs(projected[0][0] + 3.0 / math.sqrt(2.0)) < 1e-9
	assert math.abs(projected[0][1]) < 1e-9

	reconstructed := model.inverse_transform(projected) or {
		assert false, 'inverse_transform failed: ${err}'
		return
	}
	for i, row in data {
		for j, value in row {
			assert math.abs(reconstructed[i][j] - value) < 1e-9
		}
	}
}

fn test_pca_single_component_reconstruction_uses_mean() {
	mut model := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(pca_line_data()) or {
		assert false, 'fit failed: ${err}'
		return
	}
	projected := model.transform(pca_line_data()) or {
		assert false, 'transform failed: ${err}'
		return
	}
	assert projected[0].len == 1
	reconstructed := model.inverse_transform(projected) or {
		assert false, 'inverse_transform failed: ${err}'
		return
	}
	for row in reconstructed {
		assert math.abs(row[0] - row[1]) < 1e-9
	}
}

fn test_pca_handles_rank_deficient_data() {
	data := [[f64(1.0), 2.0, 3.0], [2.0, 3.0, 5.0], [3.0, 4.0, 7.0], [4.0, 5.0, 9.0]]
	mut model := new_pca(3) or {
		assert false, 'model creation failed'
		return
	}
	projected := model.fit_transform(data) or {
		assert false, 'fit_transform failed: ${err}'
		return
	}
	for value in model.explained_variance {
		assert !math.is_nan(value) && !math.is_inf(value, 0)
		assert value >= 0.0
	}
	for row in projected {
		for value in row {
			assert !math.is_nan(value) && !math.is_inf(value, 0)
		}
	}
	reconstructed := model.inverse_transform(projected) or {
		assert false, 'inverse_transform failed: ${err}'
		return
	}
	for i, original in data {
		for j, value in original {
			assert math.abs(reconstructed[i][j] - value) < 1e-8
		}
	}
}

fn test_pca_is_reproducible() {
	mut first := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	mut second := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	first.fit(pca_line_data()) or {
		assert false, 'first fit failed'
		return
	}
	second.fit(pca_line_data()) or {
		assert false, 'second fit failed'
		return
	}
	assert first.components == second.components
	assert first.explained_variance == second.explained_variance
}

fn test_pca_rejects_invalid_inputs() {
	if _ := new_pca(0) {
		assert false, 'expected zero components to be rejected'
	}
	mut model := new_pca(3) or {
		assert false, 'model creation failed'
		return
	}
	if _ := model.fit(pca_line_data()) {
		assert false, 'expected more components than features to be rejected'
	}
	mut other := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	if _ := other.fit([[f64(1.0), 2.0]]) {
		assert false, 'expected a single sample to be rejected'
	}
	if _ := other.fit([[f64(1.0), 2.0], [3.0]]) {
		assert false, 'expected ragged samples to be rejected'
	}
}

fn test_pca_overflow_safe_mean_on_constant_large_data() {
	mut model := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	model.fit([[f64(1e308)], [1e308]]) or {
		assert false, 'fit failed: ${err}'
		return
	}
	assert !math.is_nan(model.mean[0]) && !math.is_inf(model.mean[0], 0)
	assert math.abs(model.mean[0] / 1e308 - 1.0) < 1e-12
	assert model.explained_variance[0] == 0.0
	assert model.explained_variance_ratio[0] == 0.0
}

fn test_pca_rejects_overflowing_covariance() {
	mut model := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	model.fit([[f64(1e308)], [-1e308]]) or {
		assert err.msg().contains('finite'), 'unexpected error: ${err.msg()}'
		return
	}
	assert false, 'expected non-finite covariance to be rejected'
}

fn test_pca_scale_invariance_for_tiny_covariance() {
	data := [[f64(1e-8), 1e-8], [2e-8, 2e-8], [3e-8, 3e-8], [4e-8, 4e-8]]
	mut model := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(data) or {
		assert false, 'fit failed: ${err}'
		return
	}
	assert math.abs(model.explained_variance_ratio[0] - 1.0) < 1e-9
	assert math.abs(model.explained_variance_ratio[1]) < 1e-9
	assert math.abs(model.explained_variance[0] / 1e-16 - 10.0 / 3.0) < 1e-6
}

fn test_pca_transform_single_sample() {
	mut model := new_pca(2) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(pca_line_data()) or {
		assert false, 'fit failed: ${err}'
		return
	}
	projected := model.transform([[f64(3.0), 3.0]]) or {
		assert false, 'single-sample transform failed: ${err}'
		return
	}
	assert projected.len == 1
	assert math.abs(projected[0][0] - 1.0 / math.sqrt(2.0)) < 1e-9
}

fn test_pca_inverse_transform_rejects_nan_score() {
	mut model := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(pca_line_data()) or {
		assert false, 'fit failed: ${err}'
		return
	}
	model.inverse_transform([[math.nan()]]) or {
		assert err.msg().contains('finite'), 'unexpected error: ${err.msg()}'
		return
	}
	assert false, 'expected NaN score to be rejected'
}

fn test_pca_inverse_transform_rejects_inf_score() {
	mut model := new_pca(1) or {
		assert false, 'model creation failed'
		return
	}
	model.fit(pca_line_data()) or {
		assert false, 'fit failed: ${err}'
		return
	}
	model.inverse_transform([[math.inf(1)]]) or {
		assert err.msg().contains('finite'), 'unexpected error: ${err.msg()}'
		return
	}
	assert false, 'expected infinite score to be rejected'
}
