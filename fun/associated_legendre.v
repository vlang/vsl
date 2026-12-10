module fun

import math

// associated_legendre returns the degree-l, order-m associated Legendre
// function P_l^m(x) with the Condon-Shortley phase (-1)^m.
// Supported domain: integer l >= m >= 0 and |x| <= 1; m = 0 reduces to the
// ordinary Legendre polynomial P_l(x).
// NaN branches: l < 0, m < 0, m > l, |x| > 1, NaN x and infinite x.
// Method: each diagonal factor -(2k-1) is combined with sqrt((1-x)*(1+x))
// before multiplication, then the standard upward recurrence in l. This keeps
// large-order diagonal values finite instead of overflowing the double
// factorial first. Reference tests use ~1e-14 absolute tolerance for small
// orders, 1e-12 relative for the large-order diagonal and exact zero at x = +/-1.
// Values whose true magnitude exceeds f64 still overflow.
// Omissions: real or negative orders, complex arguments, error estimates and
// alternative normalizations are not implemented.
pub fn associated_legendre(l int, m int, x f64) f64 {
	if l < 0 || m < 0 || m > l || math.is_nan(x) || math.is_inf(x, 0) || math.abs(x) > 1.0 {
		return math.nan()
	}
	if m == 0 {
		return legendre_poly(l, x)
	}
	// P_m^m = (-1)^m (2m-1)!! (1-x^2)^(m/2).
	// Fold the sqrt into every factor so the double factorial never overflows
	// or underflows on its own. (1-x)*(1+x) is also more accurate than 1-x*x
	// near the endpoints, where the result must be exactly zero for m > 0.
	s := math.sqrt((1.0 - x) * (1.0 + x))
	mut pmm := 1.0
	for k := 1; k <= m; k++ {
		pmm *= -f64(2 * k - 1) * s
	}
	if l == m {
		return pmm
	}
	// P_{m+1}^m = x (2m+1) P_m^m
	pmp1 := x * f64(2 * m + 1) * pmm
	if l == m + 1 {
		return pmp1
	}
	mut prev2 := pmm // P_m^m
	mut prev1 := pmp1 // P_{m+1}^m
	for n := m + 2; n <= l; n++ {
		// P_n^m = (x (2n-1) P_{n-1}^m - (n+m-1) P_{n-2}^m) / (n-m)
		next := (x * f64(2 * n - 1) * prev1 - f64(n + m - 1) * prev2) / f64(n - m)
		prev2 = prev1
		prev1 = next
	}
	return prev1
}

fn legendre_poly(n int, x f64) f64 {
	if n == 0 {
		return 1.0
	}
	if n == 1 {
		return x
	}
	mut prev2 := 1.0
	mut prev1 := x
	for k := 1; k < n; k++ {
		next := (f64(2 * k + 1) * x * prev1 - f64(k) * prev2) / f64(k + 1)
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
