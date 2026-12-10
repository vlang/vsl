module fun

import math

// dirichlet_eta returns the Dirichlet eta function eta(s) = sum_{n=1}^inf (-1)^(n-1)/n^s.
// Defined for s > 0 via Euler transformation; non-finite or s <= 0 returns NaN.
pub fn dirichlet_eta(s f64) f64 {
	if math.is_nan(s) || math.is_inf(s, 0) || s <= 0.0 {
		return math.nan()
	}
	m := 40
	mut total := 0.0
	for k := 0; k <= m; k++ {
		mut delta := 0.0
		for j := 0; j <= k; j++ {
			binom := eta_binom(k, j)
			sign := if j % 2 == 0 { 1.0 } else { -1.0 }
			delta += sign * f64(binom) * math.pow(f64(j + 1), -s)
		}
		total += delta / math.pow(2.0, f64(k + 1))
	}
	return total
}

fn eta_binom(n int, k int) int {
	if k < 0 || k > n {
		return 0
	}
	if k == 0 || k == n {
		return 1
	}
	mut result := 1
	for i := 1; i <= k; i++ {
		result = result * (n - i + 1) / i
	}
	return result
}
