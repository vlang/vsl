module lapack64

import math

// dlasd5 computes the square root of the i-th eigenvalue of a positive
// symmetric rank-one modification of a 2×2 diagonal matrix
//
//	diag(d[0]², d[1]²) + rho * z * zᵀ,   z = (z[0], z[1])ᵀ
//
// where 0 <= d[0] < d[1] and rho > 0. i must be 1 or 2. The result sigma is
// returned together with delta (d[j] - sigma, computed accurately) and work
// (d[j] + sigma) for j = 0, 1; delta and work must have length at least 2.
//
// This is a port of the reference LAPACK routine DLASD5.
//
// dlasd5 is an internal routine. It is exported for testing purposes.
pub fn dlasd5(i int, d []f64, z []f64, mut delta []f64, rho f64, mut work []f64) f64 {
	if i != 1 && i != 2 {
		panic('lapack: dlasd5 requires i to be 1 or 2')
	}
	if d.len < 2 || z.len < 2 || delta.len < 2 || work.len < 2 {
		panic(short_a)
	}
	del := d[1] - d[0]
	delsq := del * (d[1] + d[0])
	mut tau := 0.0
	mut sigma := 0.0
	if i == 1 {
		w := 1.0 +
			4.0 * rho * (z[1] * z[1] / (d[0] + 3.0 * d[1]) - z[0] * z[0] / (3.0 * d[0] + d[1])) / del
		if w > 0 {
			b := delsq + rho * (z[0] * z[0] + z[1] * z[1])
			c := rho * z[0] * z[0] * delsq
			// tau is sigma² - d[0]².
			tau = 2.0 * c / (b + math.sqrt(math.abs(b * b - 4.0 * c)))
			// tau is now sigma - d[0].
			tau = tau / (d[0] + math.sqrt(d[0] * d[0] + tau))
			sigma = d[0] + tau
			delta[0] = -tau
			delta[1] = del - tau
			work[0] = 2.0 * d[0] + tau
			work[1] = (d[0] + tau) + d[1]
		} else {
			b := -delsq + rho * (z[0] * z[0] + z[1] * z[1])
			c := rho * z[1] * z[1] * delsq
			// tau is sigma² - d[1]².
			if b > 0 {
				tau = -2.0 * c / (b + math.sqrt(b * b + 4.0 * c))
			} else {
				tau = (b - math.sqrt(b * b + 4.0 * c)) / 2.0
			}
			// tau is now sigma - d[1].
			tau = tau / (d[1] + math.sqrt(math.abs(d[1] * d[1] + tau)))
			sigma = d[1] + tau
			delta[0] = -(del + tau)
			delta[1] = -tau
			work[0] = d[0] + tau + d[1]
			work[1] = 2.0 * d[1] + tau
		}
	} else {
		b := -delsq + rho * (z[0] * z[0] + z[1] * z[1])
		c := rho * z[1] * z[1] * delsq
		// tau is sigma² - d[1]².
		if b > 0 {
			tau = (b + math.sqrt(b * b + 4.0 * c)) / 2.0
		} else {
			tau = 2.0 * c / (-b + math.sqrt(b * b + 4.0 * c))
		}
		// tau is now sigma - d[1].
		tau = tau / (d[1] + math.sqrt(d[1] * d[1] + tau))
		sigma = d[1] + tau
		delta[0] = -(del + tau)
		delta[1] = -tau
		work[0] = d[0] + tau + d[1]
		work[1] = 2.0 * d[1] + tau
	}
	return sigma
}
