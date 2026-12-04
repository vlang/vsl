module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_shi_chi_reference_values() {
	assert_close(shi(0.0), 0.0, 1e-15)
	assert_close(shi(1.0), 1.0572508753757284, 1e-12)
	assert_close(chi(1.0), 0.8378669409802082, 1e-12)
	assert_close(shi(2.0), 2.501567433354976, 1e-10)
}

fn test_shi_oddness() {
	assert_close(shi(-1.0), -shi(1.0), 1e-15)
}

fn test_shi_chi_domains() {
	assert math.is_nan(chi(0.0))
	assert math.is_nan(chi(-1.0))
	assert math.is_nan(shi(math.nan()))
	assert math.is_nan(chi(math.nan()))
}
