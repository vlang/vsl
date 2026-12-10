module fun

import math

// zeta returns the Riemann zeta function zeta(s) for real s.
// zeta(1) is a pole (returns +inf). Non-finite input returns NaN.
pub fn zeta(s f64) f64 {
	if math.is_nan(s) {
		return math.nan()
	}
	if math.is_inf(s, 0) {
		return math.nan()
	}
	if s == 1.0 {
		return math.inf(1)
	}
	if s == 0.0 {
		return -0.5
	}
	if s < 0.0 && s == math.floor(s) && int(s) % 2 == 0 {
		return 0.0
	}
	if s < 0.0 {
		// Functional equation: zeta(s) = 2^s * pi^(s-1) * sin(pi*s/2) * Gamma(1-s) * zeta(1-s)
		// Here 1-s >= 1, so zeta(1-s) converges.
		return math.pow(2.0, s) * math.pow(math.pi, s - 1.0) * math.sin(math.pi * s / 2.0) *
			math.gamma(1.0 - s) * zeta_series(1.0 - s)
	}
	// s > 0, s != 1: use the Dirichlet eta (alternating zeta) relation:
	// zeta(s) = eta(s) / (1 - 2^(1-s)), eta(s) = sum (-1)^(n-1)/n^s.
	return dirichlet_eta(s) / (1.0 - math.pow(2.0, 1.0 - s))
}

// zeta_series computes zeta(s) for s > 1 via direct summation with an
// Euler-Maclaurin tail correction for high precision.
fn zeta_series(s f64) f64 {
	n := 1000
	mut sum := 0.0
	for i := 1; i <= n; i++ {
		sum += 1.0 / math.pow(f64(i), s)
	}
	// Tail: sum_{k=n+1}^\infty k^-s via Euler-Maclaurin, starting at m=n+1.
	x := f64(n + 1)
	tail := math.pow(x, 1.0 - s) / (s - 1.0) + 0.5 * math.pow(x, -s) +
		(s / 12.0) * math.pow(x, -s - 1.0) -
		(s * (s + 1.0) * (s + 2.0) / 720.0) * math.pow(x, -s - 3.0) +
		(s * (s + 1.0) * (s + 2.0) * (s + 3.0) * (s + 4.0) / 30240.0) *
			math.pow(x, -s - 5.0)
	return sum + tail
}
