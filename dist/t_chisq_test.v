module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_students_t() {
	assert_close(students_t_pdf(0.0, 1.0)!, 1.0 / math.pi, 1e-14)
	assert_close(students_t_cdf(0.0, 1.0)!, 0.5, 1e-14)
	assert_close(students_t_cdf(1.0, 1.0)!, 0.75, 1e-12)
	assert_close(students_t_cdf(-1.0, 1.0)!, 0.25, 1e-12)
}

fn test_chi_square() {
	assert_close(chi_square_pdf(1.0, 2.0)!, 0.5 * math.exp(-0.5), 1e-14)
	assert_close(chi_square_cdf(1.0, 2.0)!, 1.0 - math.exp(-0.5), 1e-12)
}

fn test_t_chisq_domains() {
	if _ := students_t_pdf(0.0, 0.0) {
		assert false, 'expected error for nu=0'
	}
	if _ := chi_square_pdf(0.0, 2.0) {
		assert false, 'expected error for x=0'
	}
	if _ := chi_square_cdf(-1.0, 2.0) {
		assert false, 'expected error for negative x'
	}
}
