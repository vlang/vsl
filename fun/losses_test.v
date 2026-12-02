module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_mse_mae() {
	assert_close(mse([1.0, 2.0, 3.0], [1.0, 2.0, 3.0])!, 0.0, 1e-15)
	assert_close(mse([0.0, 2.0], [0.0, 0.0])!, 2.0, 1e-15)
	assert_close(mae([0.0, 2.0], [0.0, 0.0])!, 1.0, 1e-15)
}

fn test_binary_cross_entropy() {
	// perfect predictions with eps clipping
	assert binary_cross_entropy([1.0, 0.0], [1.0, 0.0], 1e-7)! < 1e-6
}

fn test_huber() {
	assert_close(huber([0.0, 2.0], [0.0, 0.0], 1.0)!, (0.0 + 1.5) / 2.0, 1e-15)
}

fn test_losses_domains() {
	if _ := mse([1.0], [1.0, 2.0]) {
		assert false, 'expected error for unequal lengths'
	}
	if _ := binary_cross_entropy([0.5], [2.0], 1e-7) {
		assert false, 'expected error for invalid target'
	}
	if _ := huber([1.0], [1.0], 0.0) {
		assert false, 'expected error for delta=0'
	}
}
