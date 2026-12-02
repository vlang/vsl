module dist

import math
import vsl.fun

fn t_chisq_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// students_t_pdf returns the Student's t density with nu degrees of freedom.
pub fn students_t_pdf(x f64, nu f64) !f64 {
	if !t_chisq_finite_positive(nu) || math.is_nan(x) || math.is_inf(x, 0) {
		return error('dist.students_t_pdf: require finite x and positive nu')
	}
	log_const := math.log_gamma((nu + 1.0) / 2.0) - math.log_gamma(nu / 2.0) -
		0.5 * math.log(nu * math.pi)
	exponent := -((nu + 1.0) / 2.0) * math.log(1.0 + x * x / nu)
	return math.exp(log_const + exponent)
}

// students_t_cdf returns P(T <= x) for Student's t with nu degrees of freedom.
pub fn students_t_cdf(x f64, nu f64) !f64 {
	if !t_chisq_finite_positive(nu) || math.is_nan(x) {
		return error('dist.students_t_cdf: require finite x and positive nu')
	}
	if math.is_inf(x, 1) {
		return 1.0
	}
	if math.is_inf(x, -1) {
		return 0.0
	}
	ib := fun.betainc(nu / 2.0, 0.5, nu / (nu + x * x)) or { return err }
	half := 0.5 * ib
	if x >= 0.0 {
		return 1.0 - half
	}
	return half
}

// chi_square_pdf returns the chi-square density with k degrees of freedom at x > 0.
pub fn chi_square_pdf(x f64, k f64) !f64 {
	if !t_chisq_finite_positive(k) || math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return error('dist.chi_square_pdf: require x>0 and positive finite k')
	}
	log_density := (k / 2.0 - 1.0) * math.log(x) - x / 2.0 - (k / 2.0) * math.log(2.0) -
		math.log_gamma(k / 2.0)
	return math.exp(log_density)
}

// chi_square_cdf returns P(X <= x) for chi-square with k degrees of freedom.
pub fn chi_square_cdf(x f64, k f64) !f64 {
	if !t_chisq_finite_positive(k) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('dist.chi_square_cdf: require x>=0 and positive finite k')
	}
	if x == 0.0 {
		return 0.0
	}
	return fun.gammainc(k / 2.0, x / 2.0) or { return err }
}
