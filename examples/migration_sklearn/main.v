module main

import os
import vsl.ml
import vsl.metrics
import vsl.preprocessing

fn main() {
	training := [[f64(1.0), 1.0], [2.0, 3.0], [3.0, 2.0], [4.0, 5.0]]
	targets := [f64(3.0), 8.0, 7.0, 14.0]

	mut scaler := preprocessing.StandardScaler.new()
	scaled := scaler.fit_transform(training) or {
		eprintln('scaling failed: ${err}')
		return
	}
	path := os.join_path(os.vtmp_dir(), 'vsl_migration_sklearn_scaler.json')
	defer {
		os.rm(path) or {}
	}
	scaler.save_json(path) or {
		eprintln('scaler save failed: ${err}')
		return
	}
	artifact := preprocessing.load_scaler_artifact(path) or {
		eprintln('scaler load failed: ${err}')
		return
	}

	mut data := ml.Data.from_raw_xy_sep(scaled, targets) or {
		eprintln('data construction failed: ${err}')
		return
	}
	mut model := ml.LinReg.new(mut data, 'migration')
	model.train()
	model_path := os.join_path(os.vtmp_dir(), 'vsl_migration_sklearn_model.json')
	defer {
		os.rm(model_path) or {}
	}
	model.save_json(model_path) or {
		eprintln('model save failed: ${err}')
		return
	}
	restored := ml.load_linear_artifact(model_path) or {
		eprintln('model load failed: ${err}')
		return
	}

	mut predictions := []f64{len: scaled.len}
	mut restored_predictions := []f64{len: scaled.len}
	for i, row in scaled {
		predictions[i] = model.predict(row)
		restored_predictions[i] = restored.predict(row) or {
			eprintln('artifact predict failed: ${err}')
			return
		}
	}
	println('scaler artifact features=${artifact.n_features()}')
	println('MSE=${metrics.mean_squared_error(targets, predictions)!}')
	println('R2=${metrics.r2_score(targets, predictions)!}')
	println('max artifact prediction difference=')
	mut largest := 0.0
	for i in 0 .. predictions.len {
		largest = math_max(largest, math_abs(predictions[i] - restored_predictions[i]))
	}
	println('${largest:.3e}')
}

fn math_abs(value f64) f64 {
	return if value < 0.0 { -value } else { value }
}

fn math_max(a f64, b f64) f64 {
	return if a > b { a } else { b }
}
