module main

import vsl.ml

fn main() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 1.0, 1.0, 1.0]
	mut model := ml.AdaBoostClassifier.new(10, 1.0) or {
		eprintln('could not create model: ${err}')
		return
	}
	model.fit(data, target) or {
		eprintln('fit failed: ${err}')
		return
	}
	println('Classes: ${model.classes_}')
	for x in [f64(1.0), 2.5, 4.0, 6.0] {
		score := model.decision_function([x]) or {
			eprintln('decision_function failed: ${err}')
			return
		}
		probabilities := model.predict_proba([x]) or {
			eprintln('predict_proba failed: ${err}')
			return
		}
		label := model.predict([x]) or {
			eprintln('predict failed: ${err}')
			return
		}
		println('x=${x}: class=${label:.1f}, score=${score:.6f}, probabilities=${probabilities}')
	}
}
