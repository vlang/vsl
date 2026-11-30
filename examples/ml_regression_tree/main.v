module main

import vsl.ml

fn main() {
	data := [[f64(1.0)], [2.0], [3.0], [4.0], [5.0], [6.0]]
	target := [f64(0.0), 0.0, 0.0, 10.0, 10.0, 10.0]
	mut model := ml.DecisionTreeRegressor.new(4, 1, 0.0) or {
		eprintln('could not create model: ${err}')
		return
	}
	model.fit(data, target) or {
		eprintln('fit failed: ${err}')
		return
	}
	predictions := model.predict_many(data) or {
		eprintln('predict failed: ${err}')
		return
	}
	for i, row in data {
		println('x=${row[0]:.1f}: target=${target[i]:.1f}, predicted=${predictions[i]:.6f}')
	}
	println('Prediction at x=2.5: ${model.predict([f64(2.5)])!}')
	println('Prediction at x=5.0: ${model.predict([f64(5.0)])!}')
}
