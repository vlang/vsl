module lapack64

import math

// dlasd4 computes the square root of the i-th updated eigenvalue of a
// positive symmetric rank-one modification of a positive definite diagonal
// matrix,
//
//	diag(d[0]², ..., d[n-1]²) + rho * z * zᵀ,
//
// where 0 <= d[0] < d[1] < ... < d[n-1], rho > 0 and ||z||₂ = 1. The updated
// eigenvalues interlace the old ones, so the i-th root sigma (i is 1-based)
// lies in (d[i-1], d[i]) for i < n and in (d[n-1], sqrt(d[n-1]² + rho)] for
// i = n. It is the i-th root of the secular equation
//
//	f(σ) = 1/rho + Σ_j z[j]² / ((d[j]-σ)(d[j]+σ)) = 0.
//
// On exit delta[j] = d[j] - sigma and work[j] = d[j] + sigma, both evaluated
// without cancellation (relative to the pole nearest to sigma), which is what
// the Gu-Eisenstat vector computation of dlasd3 requires. delta and work must
// have length at least n.
//
// The roots are found with safeguarded rational interpolation: the secular
// function is split into the parts belonging to the two poles adjacent to the
// root, each fitted by a single pole term matching the value and slope, and
// the resulting quadratic is solved for the step. Every iterate stays inside a
// bracket that is tightened on each evaluation, with bisection as the
// fallback, so the iteration cannot diverge. The returned info is 0 on
// success and 1 if the iteration did not converge in 400 steps.
//
// This follows the algorithm of the reference LAPACK routine DLASD4 (origin
// shift to the closest pole, Li's "middle way" interpolation, errors bounded
// by rounding in the evaluation of f) and shares its interface; it is not a
// line-by-line port.
//
// dlasd4 is an internal routine. It is exported for testing purposes.
pub fn dlasd4(n int, i int, d []f64, z []f64, mut delta []f64, rho f64, mut work []f64) (f64, int) {
	if n < 1 {
		panic(n_lt0)
	}
	if i < 1 || i > n {
		panic('lapack: dlasd4 index out of range')
	}
	if d.len < n || z.len < n || delta.len < n || work.len < n {
		panic(short_a)
	}
	if n == 1 {
		delta[0] = 1.0
		work[0] = 1.0
		return math.sqrt(d[0] * d[0] + rho * z[0] * z[0]), 0
	}
	if n == 2 {
		return dlasd5(i, d, z, mut delta, rho, mut work), 0
	}
	eps := dlamch_e
	rhoinv := 1.0 / rho
	p := i - 1
	mut zz := 0.0
	for j in 0 .. n {
		zz += z[j] * z[j]
	}

	// Choose the origin (the closest pole) and the bracket [lo, hi] for the
	// offset eta = sigma - d[org].
	mut org := p
	mut lo := 0.0
	mut hi := 0.0
	if p < n - 1 {
		em := (d[p + 1] - d[p]) / 2.0
		mut w := rhoinv
		for j in 0 .. n {
			dl := (d[j] - d[p]) - em
			om := (d[j] + d[p]) + em
			w += z[j] * z[j] / (dl * om)
		}
		if w >= 0 {
			hi = em
		} else {
			org = p + 1
			lo = -em
		}
	} else {
		hi = rho * zz / (d[p] + math.sqrt(d[p] * d[p] + rho * zz))
	}
	mut dmo := []f64{len: n}
	mut dpo := []f64{len: n}
	for j in 0 .. n {
		dmo[j] = d[j] - d[org]
		dpo[j] = d[j] + d[org]
	}
	// The two poles whose terms are interpolated exactly.
	l := if p < n - 1 { p } else { n - 2 }
	r := l + 1

	mut eta := 0.5 * (lo + hi)
	mut info := 1
	for iter in 0 .. 400 {
		mut psi := 0.0
		mut dpsi := 0.0
		mut phi := 0.0
		mut dphi := 0.0
		mut abssum := 0.0
		for j in 0 .. n {
			dl := dmo[j] - eta
			om := dpo[j] + eta
			delta[j] = dl
			work[j] = om
			t := z[j] / (dl * om)
			tz := z[j] * t
			if j <= l {
				psi += tz
				dpsi += t * t
			} else {
				phi += tz
				dphi += t * t
			}
			abssum += math.abs(tz)
		}
		w := rhoinv + psi + phi
		errretm := 8.0 * abssum + rhoinv
		if math.abs(w) <= eps * errretm {
			info = 0
			break
		}
		if w < 0 {
			lo = eta
		} else {
			hi = eta
		}
		if hi - lo <= 2.0 * eps * math.max(math.abs(lo), math.abs(hi)) {
			info = 0
			break
		}

		// Interpolation step. d1 and d2 are d[l]² - s and d[r]² - s.
		d1 := delta[l] * work[l]
		d2 := delta[r] * work[r]
		cc := w - d1 * dpsi - d2 * dphi
		aa := (d1 + d2) * w - d1 * d2 * (dpsi + dphi)
		bb := d1 * d2 * w
		sg := d[org] + eta
		mut next := eta
		mut have := false
		if !(iter >= 8 && iter % 2 == 1) {
			mut r1 := 0.0
			mut r2 := 0.0
			mut nroots := 0
			if cc == 0.0 {
				if aa != 0.0 {
					r1 = bb / aa
					nroots = 1
				}
			} else {
				sq := math.sqrt(math.max(aa * aa - 4.0 * bb * cc, 0.0))
				q := if aa >= 0 { aa + sq } else { aa - sq }
				r1 = q / (2.0 * cc)
				nroots = 1
				if q != 0.0 {
					r2 = 2.0 * bb / q
					nroots = 2
				}
			}
			for k in 0 .. nroots {
				x := if k == 0 { r1 } else { r2 }
				tmp := sg * sg + x
				if !(tmp > 0) || math.is_nan(x) || math.is_inf(x, 0) {
					continue
				}
				en := eta + x / (sg + math.sqrt(tmp))
				if !(en > lo && en < hi) || (w < 0) != (en > eta) {
					continue
				}
				if !have || math.abs(en - eta) < math.abs(next - eta) {
					next = en
					have = true
				}
			}
		}
		if !have {
			if lo != 0.0 && hi != 0.0 && (lo > 0) == (hi > 0) {
				g := math.sqrt(lo * hi)
				next = if lo > 0 { g } else { -g }
			} else {
				next = 0.5 * (lo + hi)
			}
		}
		if next == eta {
			info = 0
			break
		}
		eta = next
	}
	return d[org] + eta, info
}
