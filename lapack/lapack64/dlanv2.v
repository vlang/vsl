module lapack64

import math

// dlanv2 computes the Schur factorization of a real 2×2 nonsymmetric matrix
// in standardized form:
//
//	[ a b ]  =  [ cs -sn ] [ aa bb ] [  cs sn ]
//	[ c d ]     [ sn  cs ] [ cc dd ] [ -sn cs ]
//
// where either cc = 0 so that (aa, dd) are real eigenvalues, or aa = dd and
// bb*cc < 0 so that aa ± sqrt(bb*cc)·i are complex conjugate eigenvalues. It
// returns (aa, bb, cc, dd, rt1r, rt1i, rt2r, rt2i, cs, sn).
//
// The algorithm is LAPACK DLANV2 (BSD-3-Clause, University of Tennessee et
// al., as updated in LAPACK 3.7 with the scaling safeguard of Baudin and
// Kahan), following the gonum/lapack port.
pub fn dlanv2(a_ f64, b_ f64, c_ f64, d_ f64) (f64, f64, f64, f64, f64, f64, f64, f64, f64, f64) {
	mut a := a_
	mut b := b_
	mut c := c_
	mut d := d_
	multpl := 4.0
	eps := dlamch_p
	mut cs := 1.0
	mut sn := 0.0
	if c == 0 {
		// nothing to do
	} else if b == 0 {
		// Swap rows and columns.
		cs = 0
		sn = 1
		tmp := d
		d = a
		a = tmp
		b = -c
		c = 0
	} else if a - d == 0 && math.signbit(b) != math.signbit(c) {
		// nothing to do
	} else {
		mut temp := a - d
		mut p := 0.5 * temp
		bcmax := math.max(math.abs(b), math.abs(c))
		bcmis := math.min(math.abs(b), math.abs(c)) * math.copysign(1.0, b) * math.copysign(1.0,
			c)
		mut scale := math.max(math.abs(p), bcmax)
		mut z := p / scale * p + bcmax / scale * bcmis
		if z >= multpl * eps {
			// Real eigenvalues. Compute a and d.
			z = p + math.copysign(math.sqrt(scale) * math.sqrt(z), p)
			a = d + z
			d -= bcmax / z * bcmis
			// Compute b and the rotation matrix.
			tau := dlapy2(c, z)
			cs = z / tau
			sn = c / tau
			b -= c
			c = 0
		} else {
			// Complex eigenvalues, or real (almost) equal eigenvalues. Make
			// diagonal elements equal.
			safmn2 := math.pow(2.0, math.floor(math.log2(dlamch_s / eps) / 2))
			safmx2 := 1 / safmn2
			mut sigma := b + c
			for _ in 0 .. 20 {
				scale = math.max(math.abs(temp), math.abs(sigma))
				if scale >= safmx2 {
					sigma *= safmn2
					temp *= safmn2
				} else if scale <= safmn2 {
					sigma *= safmx2
					temp *= safmx2
				} else {
					break
				}
			}
			p = 0.5 * temp
			mut tau := dlapy2(sigma, temp)
			cs = math.sqrt(0.5 * (1 + math.abs(sigma) / tau))
			sn = -(p / (tau * cs)) * math.copysign(1.0, sigma)
			// Compute [aa bb; cc dd] = [a b; c d][cs -sn; sn cs].
			aa := a * cs + b * sn
			bb := -a * sn + b * cs
			cc := c * cs + d * sn
			dd := -c * sn + d * cs
			// Compute [a b; c d] = [cs sn; -sn cs][aa bb; cc dd].
			a = aa * cs + cc * sn
			b = bb * cs + dd * sn
			c = -aa * sn + cc * cs
			d = -bb * sn + dd * cs
			temp = 0.5 * (a + d)
			a = temp
			d = temp
			if c != 0 {
				if b != 0 {
					if math.signbit(b) == math.signbit(c) {
						// Real eigenvalues: reduce to upper triangular form.
						sab := math.sqrt(math.abs(b))
						sac := math.sqrt(math.abs(c))
						p = math.copysign(sab * sac, c)
						tau = 1 / math.sqrt(math.abs(b + c))
						a = temp + p
						d = temp - p
						b -= c
						c = 0
						cs1 := sab * tau
						sn1 := sac * tau
						temp = cs * cs1 - sn * sn1
						sn = cs * sn1 + sn * cs1
						cs = temp
					}
				} else {
					b = -c
					c = 0
					temp = cs
					cs = -sn
					sn = temp
				}
			}
		}
	}
	rt1r := a
	rt2r := d
	mut rt1i := 0.0
	mut rt2i := 0.0
	if c != 0 {
		rt1i = math.sqrt(math.abs(b)) * math.sqrt(math.abs(c))
		rt2i = -rt1i
	}
	return a, b, c, d, rt1r, rt1i, rt2r, rt2i, cs, sn
}
