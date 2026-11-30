module main

import math
import vsl.preprocessing

// The scorer uses only even-numbered rows. Odd rows are held out and cannot
// influence feature selection, which makes the contract leakage-safe by
// construction: the selector never sees a validation label.
fn heldout_correlation(data [][]f64, target []f64, features []int) !f64 {
	mut projected := []f64{}
	mut responses := []f64{}
	for i, row in data {
		if i % 2 != 0 {
			continue
		}
		mut total := 0.0
		for feature in features {
			total += row[feature]
		}
		projected << total
		responses << target[i]
	}
	if projected.len < 2 {
		return error('not enough training rows')
	}
	mut mean_x := 0.0
	mut mean_y := 0.0
	for i in 0 .. projected.len {
		mean_x += projected[i]
		mean_y += responses[i]
	}
	mean_x /= f64(projected.len)
	mean_y /= f64(projected.len)
	mut covariance := 0.0
	mut variance_x := 0.0
	mut variance_y := 0.0
	for i in 0 .. projected.len {
		dx := projected[i] - mean_x
		dy := responses[i] - mean_y
		covariance += dx * dy
		variance_x += dx * dx
		variance_y += dy * dy
	}
	if variance_x == 0.0 || variance_y == 0.0 {
		return 0.0
	}
	return math.abs(covariance / math.sqrt(variance_x * variance_y))
}

fn main() {
	mut data := [][]f64{len: 40, init: []f64{len: 4}}
	mut target := []f64{len: 40}
	for i in 0 .. 40 {
		x0 := f64(i % 7) - 3.0
		x1 := f64((i * 3) % 5) - 2.0
		x2 := f64((i * 5) % 3) - 1.0
		x3 := f64((i * 7) % 11) - 5.0
		data[i] = [x0, x1, x2, x3]
		target[i] = 2.0 * x0 + x1 + 0.05 * x2
	}

	mut forward := preprocessing.SequentialForwardSelector.new(2, heldout_correlation)
	forward.fit(data, target) or {
		eprintln('forward selection failed: ${err}')
		return
	}
	println('Forward selection support: ${forward.get_support()!}')
	println('Forward selection scores: ${forward.scores_}')

	mut elimination := preprocessing.RFE.new(2, 1, heldout_correlation)
	elimination.fit(data, target) or {
		eprintln('RFE failed: ${err}')
		return
	}
	println('RFE support: ${elimination.get_support()!}')
	println('RFE scores: ${elimination.scores_}')
	println('Feature names: ${forward.get_feature_names_out(['age', 'income', 'noise_a', 'noise_b'])!}')
}
