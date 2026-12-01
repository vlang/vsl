module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_dawson_reference_values() {
	assert_close(dawson(0.0), 0.0, 1e-15)
	assert_close(dawson(0.5), 0.424436383489929, 1e-10)
	assert_close(dawson(1.0), 0.5380795069127684, 1e-10)
	assert_close(dawson(2.0), 0.301340388923792, 1e-10)
}

fn test_dawson_oddness() {
	assert_close(dawson(-1.0), -dawson(1.0), 1e-15)
}

fn test_dawson_domains() {
	assert math.is_nan(dawson(math.nan()))
	assert math.is_nan(dawson(math.inf(1)))
}
