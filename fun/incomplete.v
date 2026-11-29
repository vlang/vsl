module fun

import math

const incomplete_fpmin = 1e-300

// Regularized lower incomplete gamma P(a, x) and its complement Q(a, x).
// Both require a > 0 and x >= 0. P uses the convergent series for x < a+1
// and Q uses a continued fraction beyond it; their sum is one by construction
// only to the accuracy of the chosen branch, so each is computed directly.

fn gamma_series(a f64, x f64) !f64 {
	mut sum := 1.0 / a
	mut term := sum
	for n := 1; n <= 1000; n++ {
		term *= x / (a + f64(n))
		sum += term
		if !finite_incomplete(term) || !finite_incomplete(sum) {
			return error('fun.gammainc: series did not converge to a finite value')
		}
		if math.abs(term) < math.abs(sum) * 1e-16 {
			return sum * math.exp(-x + a * math.log(x) - log_gamma(a))
		}
	}
	return error('fun.gammainc: series exceeded the iteration limit')
}

fn gamma_continued_fraction(a f64, x f64) !f64 {
	mut b := x + 1.0 - a
	mut c := 1.0 / incomplete_fpmin
	mut d := 1.0 / b
	mut h := d
	for i := 1; i <= 1000; i++ {
		an := -f64(i) * (f64(i) - a)
		b += 2.0
		d = an * d + b
		if math.abs(d) < incomplete_fpmin {
			d = incomplete_fpmin
		}
		c = b + an / c
		if math.abs(c) < incomplete_fpmin {
			c = incomplete_fpmin
		}
		d = 1.0 / d
		delta := d * c
		h *= delta
		if !finite_incomplete(h) {
			return error('fun.gammaincc: continued fraction diverged')
		}
		if math.abs(delta - 1.0) < 1e-16 {
			return h
		}
	}
	return error('fun.gammaincc: continued fraction exceeded the iteration limit')
}

fn finite_incomplete(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

fn check_incomplete_gamma(a f64, x f64, name string) ! {
	if math.is_nan(a) || math.is_inf(a, 0) || a <= 0.0 {
		return error('${name}: shape a must be positive and finite')
	}
	if math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('${name}: x must be finite and non-negative')
	}
}

// gammainc returns the regularized lower incomplete gamma P(a, x).
pub fn gammainc(a f64, x f64) !f64 {
	check_incomplete_gamma(a, x, 'fun.gammainc') or {
		return err
	}
	if x == 0.0 {
		return 0.0
	}
	if x < a + 1.0 {
		return gamma_series(a, x)
	}
	result := 1.0 - math.exp(-x + a * math.log(x) - log_gamma(a)) *
		(gamma_continued_fraction(a, x) or { return err })
	return math.max(0.0, math.min(1.0, result))
}

// gammaincc returns the regularized upper incomplete gamma Q(a, x).
pub fn gammaincc(a f64, x f64) !f64 {
	check_incomplete_gamma(a, x, 'fun.gammaincc') or {
		return err
	}
	if x == 0.0 {
		return 1.0
	}
	if x < a + 1.0 {
		return 1.0 - (gamma_series(a, x) or { return err })
	}
	return math.max(0.0, math.min(1.0,
		math.exp(-x + a * math.log(x) - log_gamma(a)) *
			(gamma_continued_fraction(a, x) or { return err })))
}

fn beta_continued_fraction(a f64, b f64, x f64) !f64 {
	qab := a + b
	qap := a + 1.0
	qam := a - 1.0
	mut c := 1.0
	mut d := 1.0 - qab * x / qap
	if math.abs(d) < incomplete_fpmin {
		d = incomplete_fpmin
	}
	d = 1.0 / d
	mut h := d
	for m := 1; m <= 1000; m++ {
		m2 := 2 * m
		mf := f64(m)
		mut aa := mf * (b - mf) * x / ((qam + f64(m2)) * (a + f64(m2)))
		d = 1.0 + aa * d
		if math.abs(d) < incomplete_fpmin {
			d = incomplete_fpmin
		}
		c = 1.0 + aa / c
		if math.abs(c) < incomplete_fpmin {
			c = incomplete_fpmin
		}
		d = 1.0 / d
		h *= d * c
		aa = -(a + mf) * (qab + mf) * x / ((a + f64(m2)) * (qap + f64(m2)))
		d = 1.0 + aa * d
		if math.abs(d) < incomplete_fpmin {
			d = incomplete_fpmin
		}
		c = 1.0 + aa / c
		if math.abs(c) < incomplete_fpmin {
			c = incomplete_fpmin
		}
		d = 1.0 / d
		delta := d * c
		h *= delta
		if !finite_incomplete(h) {
			return error('fun.betainc: continued fraction diverged')
		}
		if math.abs(delta - 1.0) < 1e-15 {
			return h
		}
	}
	return error('fun.betainc: continued fraction exceeded the iteration limit')
}

// betainc returns the regularized incomplete beta I_x(a, b) for a, b > 0
// and x in [0, 1]. The symmetric form I_x(a,b) = 1 - I_{1-x}(b,a) is used
// for x > (a+1)/(a+b+2) to keep the continued fraction convergent.
pub fn betainc(a f64, b f64, x f64) !f64 {
	if math.is_nan(a) || math.is_inf(a, 0) || math.is_nan(b) || math.is_inf(b, 0)
		|| a <= 0.0 || b <= 0.0 {
		return error('fun.betainc: a and b must be positive and finite')
	}
	if math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 || x > 1.0 {
		return error('fun.betainc: x must lie in [0, 1]')
	}
	if x == 0.0 {
		return 0.0
	}
	if x == 1.0 {
		return 1.0
	}
	log_front := log_gamma(a + b) - log_gamma(a) - log_gamma(b) +
		a * math.log(x) + b * math.log(1.0 - x)
	front := math.exp(log_front)
	if x < (a + 1.0) / (a + b + 2.0) {
		value := front * (beta_continued_fraction(a, b, x) or { return err }) / a
		return math.max(0.0, math.min(1.0, value))
	}
	complement := front * (beta_continued_fraction(b, a, 1.0 - x) or { return err }) / b
	return math.max(0.0, math.min(1.0, 1.0 - complement))
}
