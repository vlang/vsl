module main

import os
import vsl.ml
import vsl.metrics
import vsl.preprocessing

fn main() {
	training := [[f64(1.0), 1.0], [2.0, 3.0], [3.0, 2.0], [4.0, 5.0], [5.0, 4.0], [6.0, 6.0]]
	targets := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]

	mut scaler := preprocessing.StandardScaler.new()
	scaled := scaler.fit_transform(training) or {
		eprintln('scaling failed: ${err}')
		return
	}

	mut data := ml.Data.from_raw_xy_sep(scaled, targets) or {
		eprintln('data construction failed: ${err}')
		return
	}
	mut model := ml.LogReg.new(mut data, 'migration')
	model.train(epochs: 1000, learning_rate: 0.1)

	path := os.join_path(os.vtmp_dir(), 'vsl_migration_sklearn_logreg.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		eprintln('model save failed: ${err}')
		return
	}
	artifact := ml.load_logreg_artifact(path) or {
		eprintln('model load failed: ${err}')
		return
	}

	mut probabilities := []f64{len: scaled.len}
	mut restored_probabilities := []f64{len: scaled.len}
	for i, row in scaled {
		probabilities[i] = model.predict(row)
		restored_probabilities[i] = artifact.predict(row) or {
			eprintln('artifact predict failed: ${err}')
			return
		}
	}
	println('artifact features=${artifact.n_features()}')
	println('log_loss=${metrics.log_loss(targets, probabilities)!}')

	mut largest := 0.0
	for i in 0 .. probabilities.len {
		largest = math_max(largest, math_abs(probabilities[i] - restored_probabilities[i]))
	}
	println('max artifact prediction difference=${largest:.3e}')
}

fn math_abs(value f64) f64 {
	return if value < 0.0 { -value } else { value }
}

fn math_max(a f64, b f64) f64 {
	return if a > b { a } else { b }
}
