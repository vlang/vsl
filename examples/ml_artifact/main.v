module main

import math
import os
import vsl.ml

fn main() {
	mut data := ml.Data.from_raw_xy_sep([
		[1.0],
		[2.0],
		[3.0],
		[4.0],
		[5.0],
	], [f64(2.0), 4.1, 5.9, 8.2, 9.8])!
	mut model := ml.LinReg.new(mut data, 'linear')
	model.train()

	path := os.join_path(os.vtmp_dir(), 'vsl_ml_artifact_example.json')
	defer {
		os.rm(path) or {}
	}
	model.save_json(path) or {
		eprintln('save failed: ${err}')
		return
	}
	artifact := ml.load_linear_artifact(path) or {
		eprintln('load failed: ${err}')
		return
	}
	println('Artifact schema: ${artifact.schema} v${artifact.version} (${artifact.model})')
	println('Features: ${artifact.n_features()}, weights: ${artifact.weights}, bias: ${artifact.bias}')
	for x in [f64(1.5), 3.5] {
		expected := model.predict([x])
		actual := artifact.predict([x]) or {
			eprintln('predict failed: ${err}')
			return
		}
		println('x=${x}: model=${expected:.6f}, artifact=${actual:.6f}, diff=${math.abs(expected - actual):.3e}')
	}
}
