module lapack64

import math

// dlas2 computes the singular values of the 2×2 matrix
//
//	[ f g ]
//	[ 0 h ]
//
// ssmin is the smaller singular value and ssmax is the larger one.
//
// dlas2 is an internal routine. It is exported for testing purposes.
pub fn dlas2(f f64, g f64, h f64) (f64, f64) {
	fa := math.abs(f)
	ga := math.abs(g)
	ha := math.abs(h)
	fhmn := math.min(fa, ha)
	fhmx := math.max(fa, ha)
	if fhmn == 0 {
		if fhmx == 0 {
			return 0.0, ga
		}
		mx := math.max(fhmx, ga)
		mn := math.min(fhmx, ga)
		r := mn / mx
		return 0.0, mx * math.sqrt(1 + r * r)
	}
	if ga < fhmx {
		as_ := 1 + fhmn / fhmx
		at := (fhmx - fhmn) / fhmx
		au := (ga / fhmx) * (ga / fhmx)
		c := 2 / (math.sqrt(as_ * as_ + au) + math.sqrt(at * at + au))
		return fhmn * c, fhmx / c
	}
	au := fhmx / ga
	if au == 0 {
		// Avoid possible harmful underflow if the exponent range of the
		// machine is symmetric.
		return (fhmn * fhmx) / ga, ga
	}
	as_ := 1 + fhmn / fhmx
	at := (fhmx - fhmn) / fhmx
	c := 1 / (math.sqrt(1 + (as_ * au) * (as_ * au)) + math.sqrt(1 + (at * au) * (at * au)))
	mut ssmin := (fhmn * c) * au
	ssmin += ssmin
	return ssmin, ga / (c + c)
}
