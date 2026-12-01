module lapack64

import math

// dlasv2 computes the singular value decomposition of a 2×2 triangular matrix
//
//	[ f g ]
//	[ 0 h ]
//
// On return, abs(ssmax) is the larger singular value, abs(ssmin) is the
// smaller singular value, and (csl, snl) and (csr, snr) are the left and
// right singular vectors for abs(ssmax), giving the decomposition
//
//	[ csl  snl ] [ f g ] [ csr -snr ]   [ ssmax   0   ]
//	[-snl  csl ] [ 0 h ] [ snr  csr ] = [  0    ssmin ]
//
// The returned tuple is (ssmin, ssmax, snr, csr, snl, csl).
//
// dlasv2 is an internal routine. It is exported for testing purposes.
pub fn dlasv2(f f64, g f64, h f64) (f64, f64, f64, f64, f64, f64) {
	mut ft := f
	mut fa := math.abs(ft)
	mut ht := h
	mut ha := math.abs(h)

	// pmax points to the maximum absolute element of the matrix:
	// 1 for f, 2 for g, 3 for h.
	mut pmax := 1
	swap := ha > fa
	if swap {
		pmax = 3
		ft, ht = ht, ft
		fa, ha = ha, fa
		// Now fa >= ha.
	}
	gt := g
	ga := math.abs(gt)
	mut ssmin := 0.0
	mut ssmax := 0.0
	mut clt := 0.0
	mut crt := 0.0
	mut slt := 0.0
	mut srt := 0.0
	if ga == 0 {
		// Diagonal matrix.
		ssmin = ha
		ssmax = fa
		clt = 1
		crt = 1
		slt = 0
		srt = 0
	} else {
		mut gasmal := true
		if ga > fa {
			pmax = 2
			if fa / ga < dlamch_e {
				// Case of very large ga.
				gasmal = false
				ssmax = ga
				if ha > 1 {
					ssmin = fa / (ga / ha)
				} else {
					ssmin = (fa / ga) * ha
				}
				clt = 1
				slt = ht / gt
				srt = 1
				crt = ft / gt
			}
		}
		if gasmal {
			// Normal case.
			d := fa - ha
			mut l := if d == fa { 1.0 } else { d / fa }
			// Note that 0 <= l <= 1.
			m := gt / ft
			// Note that abs(m) <= 1/macheps.
			mut t := 2 - l
			// Note that t >= 1.
			mm := m * m
			tt := t * t
			s := math.sqrt(tt + mm)
			// Note that 1 <= s <= 1 + 1/macheps.
			r := if l == 0 { math.abs(m) } else { math.sqrt(l * l + mm) }
			// Note that 0 <= r <= 1 + 1/macheps.
			a := 0.5 * (s + r)
			// Note that 1 <= a <= 1 + abs(m).
			ssmin = ha / a
			ssmax = fa * a
			if mm == 0 {
				// m is very tiny.
				if l == 0 {
					t = math.copysign(2, ft) * math.copysign(1, gt)
				} else {
					t = gt / math.copysign(d, ft) + m / t
				}
			} else {
				t = (m / (s + t) + m / (r + l)) * (1 + a)
			}
			l = math.sqrt(t * t + 4)
			crt = 2 / l
			srt = t / l
			clt = (crt + srt * m) / a
			slt = (ht / ft) * srt / a
		}
	}
	mut csl := 0.0
	mut snl := 0.0
	mut csr := 0.0
	mut snr := 0.0
	if swap {
		csl = srt
		snl = crt
		csr = slt
		snr = clt
	} else {
		csl = clt
		snl = slt
		csr = crt
		snr = srt
	}
	// Correct signs of ssmax and ssmin.
	mut tsign := 1.0
	match pmax {
		1 { tsign = math.copysign(1, csr) * math.copysign(1, csl) * math.copysign(1, f) }
		2 { tsign = math.copysign(1, snr) * math.copysign(1, csl) * math.copysign(1, g) }
		else { tsign = math.copysign(1, snr) * math.copysign(1, snl) * math.copysign(1, h) }
	}
	ssmax = math.copysign(ssmax, tsign)
	ssmin = math.copysign(ssmin, tsign * math.copysign(1, f) * math.copysign(1, h))
	return ssmin, ssmax, snr, csr, snl, csl
}
