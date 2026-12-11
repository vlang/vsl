module fun

import math

// bessel_is_integer reports whether `nu` is within rounding noise of an integer.
@[inline]
fn bessel_is_integer(nu f64) bool {
	return math.abs(nu - math.round(nu)) < 1e-12
}

// bessel_asymptotic_a returns the terms a_k / (k! (8x)^k) with
// a_k = product_{j=1..k} (mu - (2j-1)^2), used by the large-argument
// expansions of the Bessel functions.
fn bessel_asymptotic_a(mu f64, x f64, count int) []f64 {
	mut terms := []f64{cap: count + 1}
	terms << 1.0
	mut ak := 1.0
	mut fact := 1.0
	for k := 1; k <= count; k++ {
		ak *= mu - f64((2 * k - 1) * (2 * k - 1))
		fact *= f64(k)
		terms << ak / (fact * math.pow(8.0 * x, f64(k)))
	}
	return terms
}

// bessel_pq returns the P and Q asymptotic correction factors shared by the
// J, Y, I and K large-argument expansions.
fn bessel_pq(nu f64, x f64) (f64, f64) {
	mu := 4.0 * nu * nu
	terms := bessel_asymptotic_a(mu, x, 12)
	mut p := 0.0
	mut q := 0.0
	for k, t in terms {
		if k % 2 == 0 {
			sgn := if (k / 2) % 2 == 0 { 1.0 } else { -1.0 }
			p += sgn * t
		} else {
			sgn := if ((k - 1) / 2) % 2 == 0 { 1.0 } else { -1.0 }
			q += sgn * t
		}
	}
	return p, q
}

// bessel_j_series evaluates the power series for J_nu, valid for any real
// order which is not a negative integer and any x >= 0.
fn bessel_j_series(nu f64, x f64) f64 {
	half := x * 0.5
	mut term := math.pow(half, nu) / gamma(nu + 1.0)
	mut sum := 1.0
	mut t := 1.0
	for k := 1; k < 500; k++ {
		t *= -(half * half) / (f64(k) * (nu + f64(k)))
		sum += t
		if math.abs(t) < math.abs(sum) * 1e-17 {
			break
		}
	}
	return term * sum
}

// bessel_j_asymptotic evaluates the large-argument expansion for J_nu.
fn bessel_j_asymptotic(nu f64, x f64) f64 {
	p, q := bessel_pq(nu, x)
	chi := x - (nu * 0.5 + 0.25) * math.pi
	s, c := math.sincos(chi)
	return math.sqrt(2.0 / (math.pi * x)) * (c * p - s * q)
}

// bessel_j_real evaluates J_nu for any real nu (including negative
// non-integer orders) and x >= 0.
fn bessel_j_real(nu f64, x f64) f64 {
	if x < 12.0 || math.abs(nu) > x {
		return bessel_j_series(nu, x)
	}
	return bessel_j_asymptotic(nu, x)
}

// bessel_i_series evaluates the power series for I_nu, valid for any real
// order which is not a negative integer and any x >= 0.
fn bessel_i_series(nu f64, x f64) f64 {
	half := x * 0.5
	mut term := math.pow(half, nu) / gamma(nu + 1.0)
	mut sum := 1.0
	mut t := 1.0
	for k := 1; k < 800; k++ {
		t *= (half * half) / (f64(k) * (nu + f64(k)))
		sum += t
		if math.abs(t) < math.abs(sum) * 1e-17 {
			break
		}
	}
	return term * sum
}

// bessel_i_asymptotic evaluates the large-argument expansion for I_nu.
fn bessel_i_asymptotic(nu f64, x f64) f64 {
	mu := 4.0 * nu * nu
	terms := bessel_asymptotic_a(mu, x, 12)
	mut sum := 0.0
	for k, t in terms {
		sgn := if k % 2 == 0 { 1.0 } else { -1.0 }
		sum += sgn * t
	}
	return math.exp(x) / math.sqrt(2.0 * math.pi * x) * sum
}

// bessel_i_real evaluates I_nu for any real nu (including negative
// non-integer orders) and x >= 0.
fn bessel_i_real(nu f64, x f64) f64 {
	if x < 600.0 || nu * nu >= x {
		return bessel_i_series(nu, x)
	}
	return bessel_i_asymptotic(nu, x)
}

// bessel_k_asymptotic evaluates the large-argument expansion for K_nu.
fn bessel_k_asymptotic(nu f64, x f64) f64 {
	mu := 4.0 * nu * nu
	terms := bessel_asymptotic_a(mu, x, 12)
	mut sum := 0.0
	for t in terms {
		sum += t
	}
	return math.sqrt(math.pi / (2.0 * x)) * math.exp(-x) * sum
}

// bessel_k_real evaluates K_nu for nu >= 0 and x > 0.
fn bessel_k_real(nu f64, x f64) f64 {
	if x > 12.0 && nu * nu < x * 0.5 {
		return bessel_k_asymptotic(nu, x)
	}
	if bessel_is_integer(nu) || math.abs(nu - math.round(nu)) < 1e-6 {
		return bessel_kn(int(math.round(nu)), x)
	}
	sn := math.sin(nu * math.pi)
	return math.pi * 0.5 * (bessel_i_real(-nu, x) - bessel_i_real(nu, x)) / sn
}

// bessel_jv returns the Bessel function of the first kind of real order
// `nu >= 0` at `x >= 0`. Integer orders delegate to `bessel_jn`, so negative
// `x` is supported only for integer orders; non-integer orders at negative
// `x` return NaN.
pub fn bessel_jv(nu f64, x f64) f64 {
	if math.is_nan(nu) || math.is_nan(x) || math.is_inf(nu, 0) {
		return math.nan()
	}
	if nu < 0.0 {
		return math.nan()
	}
	if x < 0.0 {
		if bessel_is_integer(nu) {
			return bessel_jn(int(math.round(nu)), x)
		}
		return math.nan()
	}
	if x == 0.0 {
		return if nu == 0.0 { 1.0 } else { 0.0 }
	}
	if math.is_inf(x, 0) {
		return 0.0
	}
	if bessel_is_integer(nu) {
		return bessel_jn(int(math.round(nu)), x)
	}
	return bessel_j_real(nu, x)
}

// bessel_yv returns the Bessel function of the second kind of real order
// `nu >= 0` at `x > 0` (it returns -Inf at x = 0, NaN for x < 0). Orders
// within 1e-6 of an integer delegate to `bessel_yn` to avoid the cancellation
// in the J-order relation.
pub fn bessel_yv(nu f64, x f64) f64 {
	if math.is_nan(nu) || math.is_nan(x) || math.is_inf(nu, 0) {
		return math.nan()
	}
	if nu < 0.0 {
		return math.nan()
	}
	if x < 0.0 || math.is_inf(x, 0) && x < 0 {
		return math.nan()
	}
	if x == 0.0 {
		return -math.inf(1)
	}
	if math.is_inf(x, 0) {
		return 0.0
	}
	if bessel_is_integer(nu) || math.abs(nu - math.round(nu)) < 1e-6 {
		return bessel_yn(int(math.round(nu)), x)
	}
	sn := math.sin(nu * math.pi)
	return (math.cos(nu * math.pi) * bessel_j_real(nu, x) - bessel_j_real(-nu, x)) / sn
}

// bessel_iv returns the modified Bessel function of the first kind of real
// order `nu >= 0` at `x >= 0`. Integer orders delegate to `bessel_in`;
// non-integer orders at negative `x` return NaN.
pub fn bessel_iv(nu f64, x f64) f64 {
	if math.is_nan(nu) || math.is_nan(x) || math.is_inf(nu, 0) {
		return math.nan()
	}
	if nu < 0.0 {
		return math.nan()
	}
	if x < 0.0 {
		if bessel_is_integer(nu) {
			return bessel_in(int(math.round(nu)), x)
		}
		return math.nan()
	}
	if x == 0.0 {
		return if nu == 0.0 { 1.0 } else { 0.0 }
	}
	if math.is_inf(x, 0) {
		return math.inf(1)
	}
	if bessel_is_integer(nu) {
		return bessel_in(int(math.round(nu)), x)
	}
	return bessel_i_real(nu, x)
}

// bessel_kv returns the modified Bessel function of the second kind of real
// order `nu` at `x > 0` (it returns +Inf at x = 0 and NaN for x < 0). It is
// even in `nu`. Orders within 1e-6 of an integer delegate to `bessel_kn`.
//
// Accuracy: about 1e-8 relative for `x > 12` when `nu^2 < x/2` (the
// large-argument expansion) and about 1e-6 for `x <= 12` (the I-order
// relation). For `x > 12` with `nu` comparable to or larger than `sqrt(x)`
// the I-order relation can lose most significant digits because its two
// terms nearly cancel.
pub fn bessel_kv(nu f64, x f64) f64 {
	if math.is_nan(nu) || math.is_nan(x) || math.is_inf(nu, 0) {
		return math.nan()
	}
	if nu < 0.0 {
		return bessel_kv(-nu, x)
	}
	if x < 0.0 {
		return math.nan()
	}
	if x == 0.0 {
		return math.inf(1)
	}
	if math.is_inf(x, 0) {
		return 0.0
	}
	return bessel_k_real(nu, x)
}

// spherical_bessel_in returns the modified spherical Bessel function of the
// first kind i_n(x) for n >= 0. It is even/odd in x according to the parity
// of n and returns +Inf at x = +Inf.
pub fn spherical_bessel_in(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) {
		return math.nan()
	}
	if x < 0.0 {
		even := spherical_bessel_in(n, -x)
		return if n & 1 == 0 { even } else { -even }
	}
	if x == 0.0 {
		return if n == 0 { 1.0 } else { 0.0 }
	}
	if math.is_inf(x, 0) {
		return math.inf(1)
	}
	return math.sqrt(math.pi / (2.0 * x)) * bessel_iv(f64(n) + 0.5, x)
}

// spherical_bessel_kn returns the modified spherical Bessel function of the
// second kind k_n(x) for n >= 0 and x > 0 (it returns +Inf at x = 0 and NaN
// for x < 0). It uses the numerically stable upward recurrence seeded by the
// closed forms of k_0 and k_1.
pub fn spherical_bessel_kn(n int, x f64) f64 {
	if n < 0 || x < 0.0 || math.is_nan(x) {
		return math.nan()
	}
	if x == 0.0 {
		return math.inf(1)
	}
	if math.is_inf(x, 0) {
		return 0.0
	}
	mut km := math.pi * 0.5 * math.exp(-x) / x
	if n == 0 {
		return km
	}
	mut k := math.pi * 0.5 * math.exp(-x) * (1.0 + x) / (x * x)
	for j := 1; j < n; j++ {
		kp := km + f64(2 * j + 1) / x * k
		km = k
		k = kp
	}
	return k
}
