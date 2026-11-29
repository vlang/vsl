module main

import vsl.metrics

fn main() {
	y_true := [f64(0.0), 1.0, 0.0, 1.0, 0.0, 1.0]
	y_score := [f64(0.1), 0.9, 0.3, 0.6, 0.2, 0.8]

	mut calibrator := metrics.IsotonicCalibrator{}
	calibrator.fit(y_true, y_score) or {
		eprintln('isotonic fit failed: ${err}')
		return
	}
	probabilities := calibrator.predict([f64(0.15), 0.45, 0.75]) or {
		eprintln('isotonic predict failed: ${err}')
		return
	}
	println('Isotonic knots: ${calibrator.knots}')
	println('Isotonic levels: ${calibrator.values}')
	println('Predicted probabilities: ${probabilities}')

	folds := [[0, 1], [2, 3], [4, 5]]
	out_of_fold := metrics.cross_calibrate(.isotonic, y_true, y_score, folds) or {
		eprintln('cross calibration failed: ${err}')
		return
	}
	println('Cross-fitted probabilities: ${out_of_fold}')
	println('Expected calibration error: ${metrics.expected_calibration_error(y_true, out_of_fold, 3)!:.6f}')
}
