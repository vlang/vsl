module main

import os
import vsl.preprocessing

fn main() {
	mut scaler := preprocessing.StandardScaler.new()
	training := [[f64(1.0), 10.0], [2.0, 20.0], [3.0, 30.0], [4.0, 40.0]]
	scaler.fit(training) or {
		eprintln('fit failed: ${err}')
		return
	}
	path := os.join_path(os.vtmp_dir(), 'vsl_preprocessing_artifact_example.json')
	defer {
		os.rm(path) or {}
	}
	scaler.save_json(path) or {
		eprintln('save failed: ${err}')
		return
	}
	artifact := preprocessing.load_scaler_artifact(path) or {
		eprintln('load failed: ${err}')
		return
	}
	println('artifact kind=${artifact.kind()}, features=${artifact.n_features()}')

	inference := [[f64(2.5), 25.0], [5.0, 50.0]]
	from_model := scaler.transform(inference) or {
		eprintln('model transform failed: ${err}')
		return
	}
	from_artifact := artifact.transform(inference) or {
		eprintln('artifact transform failed: ${err}')
		return
	}
	for i, row in inference {
		println('x=${row}: scaler=${from_model[i]}, artifact=${from_artifact[i]}')
	}
}
