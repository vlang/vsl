module lapack64

import math

// The dqds routines in this file (dlasq1 .. dlasq6) compute the singular
// values of a real bidiagonal matrix to high relative accuracy using the
// differential quotient-difference algorithm with shifts. The code follows
// the reference LAPACK routines of the same names (via their Go port in
// gonum, BSD-3-Clause), including the 0-based index translation, so that
// results are reproducible against the reference.

// Dqds holds the state shared by dlasq2 .. dlasq6 across calls (the scalar
// arguments the reference routines pass around).
struct Dqds {
mut:
	i0     int
	n0     int
	pp     int
	dmin   f64
	sigma  f64
	desig  f64
	qmax   f64
	n_fail int
	iter   int
	n_div  int
	ttype  int
	dmin1  f64
	dmin2  f64
	dn     f64
	dn1    f64
	dn2    f64
	g      f64
	tau    f64
}

const dqds_cbias = 1.5
const neg_zero = -0.0

// dlasq1 computes the singular values of the n×n real upper bidiagonal matrix
// with diagonal d and off-diagonal e. The singular values are returned in d
// in decreasing order. work must have length at least 4*n.
//
// The return value is 0 on success, 1 or 3 on an internal failure (d holds
// the absolute values of the input diagonal) and 2 when the iteration limit
// was exceeded (d and e then hold the partially converged bidiagonal
// matrix so that the caller can finish with another method).
//
// dlasq1 is an internal routine. It is exported for testing purposes.
pub fn dlasq1(n int, mut d []f64, mut e []f64, mut work []f64) int {
	if n < 0 {
		panic(n_lt0)
	}
	if n == 0 {
		return 0
	}
	if d.len < n {
		panic(short_d)
	}
	if e.len < n - 1 {
		panic(short_e)
	}
	if work.len < 4 * n {
		panic('lapack: insufficient length of work')
	}
	if n == 1 {
		d[0] = math.abs(d[0])
		return 0
	}
	if n == 2 {
		d[1], d[0] = dlas2(d[0], e[0], d[1])
		return 0
	}
	// Estimate the largest singular value.
	mut sigmx := 0.0
	for i in 0 .. n - 1 {
		d[i] = math.abs(d[i])
		sigmx = math.max(sigmx, math.abs(e[i]))
	}
	d[n - 1] = math.abs(d[n - 1])
	// Early return if sigmx is zero (matrix is already diagonal).
	if sigmx == 0 {
		mut ds := unsafe { d[..n] }
		dlasrt(.sort_decreasing, n, mut ds)
		return 0
	}
	for i in 0 .. n {
		sigmx = math.max(sigmx, d[i])
	}
	// Copy d and e into work (in the z format) and scale (squaring the input
	// data makes scaling by a power of the radix pointless).
	scale := math.sqrt(dlamch_p / dlamch_s)
	for i in 0 .. n {
		work[2 * i] = d[i]
	}
	for i in 0 .. n - 1 {
		work[2 * i + 1] = e[i]
	}
	dlascl(.general, 0, 0, sigmx, scale, 2 * n - 1, 1, mut work, 1)
	// Compute the q's and e's.
	for i in 0 .. 2 * n - 1 {
		work[i] *= work[i]
	}
	work[2 * n - 1] = 0
	info := dlasq2(n, mut work)
	if info == 0 {
		for i in 0 .. n {
			d[i] = math.sqrt(work[i])
		}
		dlascl(.general, 0, 0, scale, sigmx, n, 1, mut d, 1)
	} else if info == 2 {
		// Maximum number of iterations exceeded. Move data from work into d
		// and e so the calling routine can try to finish.
		for i in 0 .. n {
			d[i] = math.sqrt(work[2 * i])
			e[i] = math.sqrt(work[2 * i + 1])
		}
		dlascl(.general, 0, 0, scale, sigmx, n, 1, mut d, 1)
		dlascl(.general, 0, 0, scale, sigmx, n, 1, mut e, 1)
	}
	return info
}

// dlasq2 computes all the eigenvalues of the symmetric positive definite
// tridiagonal matrix associated with the qd array z to high relative
// accuracy. z has length at least 4*n and holds q_1, e_1, q_2, ... in its
// first 2*n-1 entries. On exit the eigenvalues are in z[0..n] in decreasing
// order. The return value is 0 on success, 1 for a negative shift, 2 when
// the maximum number of iterations is exceeded and 3 for a failure to
// converge.
//
// dlasq2 is an internal routine. It is exported for testing purposes.
pub fn dlasq2(n int, mut z []f64) int {
	if n < 0 {
		panic(n_lt0)
	}
	if n == 0 {
		return 0
	}
	if z.len < 4 * n {
		panic('lapack: insufficient length of z')
	}
	if n == 1 {
		if z[0] < 0 {
			panic('lapack: negative z value')
		}
		return 0
	}
	eps := dlamch_p
	safmin := dlamch_s
	tol := eps * 100
	tol2 := tol * tol
	if n == 2 {
		if z[1] < 0 || z[2] < 0 {
			panic('lapack: negative z value')
		} else if z[2] > z[0] {
			z[0], z[2] = z[2], z[0]
		}
		z[4] = z[0] + z[1] + z[2]
		if z[1] > z[2] * tol2 {
			mut t := 0.5 * (z[0] - z[2] + z[1])
			mut s := z[2] * (z[1] / t)
			if s <= t {
				s = z[2] * (z[1] / (t * (1 + math.sqrt(1 + s / t))))
			} else {
				s = z[2] * (z[1] / (t + math.sqrt(t) * math.sqrt(t + s)))
			}
			t = z[0] + s + z[1]
			z[2] *= z[0] / t
			z[0] = t
		}
		z[1] = z[2]
		z[5] = z[1] + z[0]
		return 0
	}
	// Check for negative data and compute sums of q's and e's.
	z[2 * n - 1] = 0
	mut emin := z[1]
	mut d := 0.0
	mut e := 0.0
	mut qmax0 := 0.0
	for k := 0; k < 2 * (n - 1); k += 2 {
		if z[k] < 0 || z[k + 1] < 0 {
			panic('lapack: negative z value')
		}
		d += z[k]
		e += z[k + 1]
		qmax0 = math.max(qmax0, z[k])
		emin = math.min(emin, z[k + 1])
	}
	if z[2 * (n - 1)] < 0 {
		panic('lapack: negative z value')
	}
	d += z[2 * (n - 1)]
	// Check for diagonality.
	if e == 0 {
		for k in 1 .. n {
			z[k] = z[2 * k]
		}
		mut zs := unsafe { z[..n] }
		dlasrt(.sort_decreasing, n, mut zs)
		z[2 * (n - 1)] = d
		return 0
	}
	trace := d + e
	// Check for zero data.
	if trace == 0 {
		z[2 * (n - 1)] = 0
		return 0
	}
	// Rearrange data for locality: Z=(q1,qq1,e1,ee1,q2,qq2,e2,ee2,...).
	for k := 2 * n; k >= 2; k -= 2 {
		z[2 * k - 1] = 0
		z[2 * k - 2] = z[k - 1]
		z[2 * k - 3] = 0
		z[2 * k - 4] = z[k - 2]
	}
	mut st := Dqds{}
	st.i0 = 0
	st.n0 = n - 1
	// Reverse the qd-array, if warranted.
	if dqds_cbias * z[4 * st.i0] < z[4 * st.n0] {
		ipn4_out := 4 * (st.i0 + st.n0 + 2)
		for i4loop := 4 * (st.i0 + 1); i4loop <= 2 * (st.i0 + st.n0 + 1); i4loop += 4 {
			i4 := i4loop - 1
			ipn4 := ipn4_out - 1
			z[i4 - 3], z[ipn4 - i4 - 4] = z[ipn4 - i4 - 4], z[i4 - 3]
			z[i4 - 1], z[ipn4 - i4 - 6] = z[ipn4 - i4 - 6], z[i4 - 1]
		}
	}
	// Initial split checking via dqd and Li's test.
	mut pp := 0
	for _ in 0 .. 2 {
		d = z[4 * st.n0 + pp]
		for i4loop := 4 * st.n0 + pp; i4loop >= 4 * (st.i0 + 1) + pp; i4loop -= 4 {
			i4 := i4loop - 1
			if z[i4 - 1] <= tol2 * d {
				z[i4 - 1] = neg_zero
				d = z[i4 - 3]
			} else {
				d = z[i4 - 3] * (d / (d + z[i4 - 1]))
			}
		}
		// dqd maps Z to ZZ plus Li's test.
		emin = z[4 * (st.i0 + 1) + pp]
		d = z[4 * st.i0 + pp]
		for i4loop := 4 * (st.i0 + 1) + pp; i4loop <= 4 * st.n0 + pp; i4loop += 4 {
			i4 := i4loop - 1
			z[i4 - 2 * pp - 2] = d + z[i4 - 1]
			if z[i4 - 1] <= tol2 * d {
				z[i4 - 1] = neg_zero
				z[i4 - 2 * pp - 2] = d
				z[i4 - 2 * pp] = 0
				d = z[i4 + 1]
			} else if safmin * z[i4 + 1] < z[i4 - 2 * pp - 2] && safmin * z[i4 - 2 * pp - 2] < z[i4 + 1] {
				tmp := z[i4 + 1] / z[i4 - 2 * pp - 2]
				z[i4 - 2 * pp] = z[i4 - 1] * tmp
				d *= tmp
			} else {
				z[i4 - 2 * pp] = z[i4 + 1] * (z[i4 - 1] / z[i4 - 2 * pp - 2])
				d = z[i4 + 1] * (d / z[i4 - 2 * pp - 2])
			}
			emin = math.min(emin, z[i4 - 2 * pp])
		}
		z[4 * (st.n0 + 1) - pp - 3] = d
		// Now find qmax.
		st.qmax = z[4 * (st.i0 + 1) - pp - 3]
		for i4loop := 4 * (st.i0 + 1) - pp + 2; i4loop <= 4 * (st.n0 + 1) + pp - 2; i4loop += 4 {
			i4 := i4loop - 1
			st.qmax = math.max(st.qmax, z[i4])
		}
		// Prepare for the next iteration on k.
		pp = 1 - pp
	}
	st.pp = 0
	st.iter = 2
	st.n_fail = 0
	st.n_div = 2 * (st.n0 - st.i0)
	mut info := 0
	mut i4 := 0
	outer: for _ in 1 .. n + 2 {
		// Test for completion.
		if st.n0 < 0 {
			// Move q's to the front.
			for k in 1 .. n {
				z[k] = z[4 * k]
			}
			// Sort and compute sum of eigenvalues.
			mut zs2 := unsafe { z[..n] }
			dlasrt(.sort_decreasing, n, mut zs2)
			e = 0
			for k := n - 1; k >= 0; k-- {
				e += z[k]
			}
			// Store trace, sum(eigenvalues) and information on performance.
			z[2 * n] = trace
			z[2 * n + 1] = e
			z[2 * n + 2] = f64(st.iter)
			z[2 * n + 3] = f64(st.n_div) / f64(n * n)
			z[2 * n + 4] = 100 * f64(st.n_fail) / f64(st.iter)
			return info
		}
		// While array unfinished do. e[n0] holds the value of sigma when
		// submatrix in i0:n0 splits from the rest of the array, but is negated.
		st.desig = 0
		st.sigma = 0
		if st.n0 != n - 1 {
			st.sigma = -z[4 * (st.n0 + 1) - 2]
		}
		if st.sigma < 0 {
			return 1
		}
		// Find last unreduced submatrix's top index i0, find qmax and emin.
		// Find Gershgorin-type bound if Q's much greater than E's.
		mut emax := 0.0
		if st.n0 > st.i0 {
			emin = math.abs(z[4 * (st.n0 + 1) - 6])
		} else {
			emin = 0
		}
		mut qmin := z[4 * (st.n0 + 1) - 4]
		st.qmax = qmin
		mut z_small := false
		for i4loop := 4 * (st.n0 + 1); i4loop >= 8; i4loop -= 4 {
			i4 = i4loop - 1
			if z[i4 - 5] <= 0 {
				z_small = true
				break
			}
			if qmin >= 4 * emax {
				qmin = math.min(qmin, z[i4 - 3])
				emax = math.max(emax, z[i4 - 5])
			}
			st.qmax = math.max(st.qmax, z[i4 - 7] + z[i4 - 5])
			emin = math.min(emin, z[i4 - 5])
		}
		if !z_small {
			i4 = 3
		}
		st.i0 = (i4 + 1) / 4 - 1
		st.pp = 0
		if st.n0 - st.i0 > 1 {
			mut dee := z[4 * st.i0]
			mut deemin := dee
			mut kmin := st.i0
			for i4loop := 4 * (st.i0 + 1) + 1; i4loop <= 4 * (st.n0 + 1) - 3; i4loop += 4 {
				i4l := i4loop - 1
				dee = z[i4l] * (dee / (dee + z[i4l - 2]))
				if dee <= deemin {
					deemin = dee
					kmin = (i4l + 4) / 4 - 1
				}
			}
			if (kmin - st.i0) * 2 < st.n0 - kmin && deemin <= 0.5 * z[4 * st.n0] {
				ipn4_out := 4 * (st.i0 + st.n0 + 2)
				st.pp = 2
				for i4loop := 4 * (st.i0 + 1); i4loop <= 2 * (st.i0 + st.n0 + 1); i4loop += 4 {
					i4l := i4loop - 1
					ipn4 := ipn4_out - 1
					z[i4l - 3], z[ipn4 - i4l - 4] = z[ipn4 - i4l - 4], z[i4l - 3]
					z[i4l - 2], z[ipn4 - i4l - 3] = z[ipn4 - i4l - 3], z[i4l - 2]
					z[i4l - 1], z[ipn4 - i4l - 6] = z[ipn4 - i4l - 6], z[i4l - 1]
					z[i4l], z[ipn4 - i4l - 5] = z[ipn4 - i4l - 5], z[i4l]
				}
			}
		}
		// Put -(initial shift) into dmin.
		st.dmin = -math.max(0, qmin - 2 * math.sqrt(qmin) * math.sqrt(emax))
		// Now i0:n0 is unreduced. pp = 0 for ping, pp = 1 for pong. pp = 2
		// indicates that flipping was applied to the Z array and that the
		// tests for deflation upon entry in dlasq3 should not be performed.
		nbig := 100 * (st.n0 - st.i0 + 1)
		for _ in 0 .. nbig {
			if st.i0 > st.n0 {
				continue outer
			}
			// While submatrix unfinished take a good dqds step.
			st.dlasq3(mut z)
			st.pp = 1 - st.pp
			// When emin is very small check for splits.
			if st.pp == 0 && st.n0 - st.i0 >= 3 {
				if z[4 * (st.n0 + 1) - 1] <= tol2 * st.qmax || z[4 * (st.n0 + 1) - 2] <= tol2 * st.sigma {
					mut splt := st.i0 - 1
					st.qmax = z[4 * st.i0]
					emin = z[4 * (st.i0 + 1) - 2]
					mut oldemn := z[4 * (st.i0 + 1) - 1]
					for i4loop := 4 * (st.i0 + 1); i4loop <= 4 * (st.n0 - 2); i4loop += 4 {
						i4l := i4loop - 1
						if z[i4l] <= tol2 * z[i4l - 3] || z[i4l - 1] <= tol2 * st.sigma {
							z[i4l - 1] = -st.sigma
							splt = i4l / 4
							st.qmax = 0
							emin = z[i4l + 3]
							oldemn = z[i4l + 4]
						} else {
							st.qmax = math.max(st.qmax, z[i4l + 1])
							emin = math.min(emin, z[i4l - 1])
							oldemn = math.min(oldemn, z[i4l])
						}
					}
					z[4 * (st.n0 + 1) - 2] = emin
					z[4 * (st.n0 + 1) - 1] = oldemn
					st.i0 = splt + 1
				}
			}
		}
		// Maximum number of iterations exceeded, restore the shift sigma and
		// place the new d's and e's in a qd array. This might need to be
		// done for several blocks.
		info = 2
		mut i1 := st.i0
		for {
			mut tempq := z[4 * st.i0]
			z[4 * st.i0] += st.sigma
			for k := st.i0 + 1; k <= st.n0; k++ {
				tempe := z[4 * (k + 1) - 6]
				z[4 * (k + 1) - 6] *= tempq / z[4 * (k + 1) - 8]
				tempq = z[4 * k]
				z[4 * k] += st.sigma + tempe - z[4 * (k + 1) - 6]
			}
			// Prepare to do this on the previous block if there is one.
			if i1 <= 0 {
				break
			}
			n1 := i1 - 1
			for i1 >= 1 && z[4 * (i1 + 1) - 6] >= 0 {
				i1 -= 1
			}
			st.sigma = -z[4 * (n1 + 1) - 2]
		}
		for k in 0 .. n {
			z[2 * k] = z[4 * k]
			// Only the block 1..n0 is unfinished. The rest of the e's must be
			// essentially zero, although sometimes other data has been stored
			// in them.
			if k < st.n0 {
				z[2 * (k + 1) - 1] = z[4 * (k + 1) - 1]
			} else {
				z[2 * (k + 1)] = 0
			}
		}
		return info
	}
	return 3
}

// dlasq3 checks for deflation, computes a shift (tau) and calls dqds. In case
// of failure it changes shifts and tries again until output is positive.
fn (mut st Dqds) dlasq3(mut z []f64) {
	n0in := st.n0
	eps := dlamch_p
	tol := eps * 100
	tol2 := tol * tol
	mut t := 0.0
	for {
		if st.n0 < st.i0 {
			return
		}
		if st.n0 == st.i0 {
			z[4 * (st.n0 + 1) - 4] = z[4 * (st.n0 + 1) + st.pp - 4] + st.sigma
			st.n0--
			continue
		}
		nn := 4 * (st.n0 + 1) + st.pp - 1
		if st.n0 != st.i0 + 1 {
			// Check whether e[n0-1] is negligible, 1 eigenvalue.
			if z[nn - 5] > tol2 * (st.sigma + z[nn - 3]) && z[nn - 2 * st.pp - 4] > tol2 * z[nn - 7] {
				// Check whether e[n0-2] is negligible, 2 eigenvalues.
				if z[nn - 9] > tol2 * st.sigma && z[nn - 2 * st.pp - 8] > tol2 * z[nn - 11] {
					break
				}
			} else {
				z[4 * (st.n0 + 1) - 4] = z[4 * (st.n0 + 1) + st.pp - 4] + st.sigma
				st.n0--
				continue
			}
		}
		if z[nn - 3] > z[nn - 7] {
			z[nn - 3], z[nn - 7] = z[nn - 7], z[nn - 3]
		}
		t = 0.5 * (z[nn - 7] - z[nn - 3] + z[nn - 5])
		if z[nn - 5] > z[nn - 3] * tol2 && t != 0 {
			mut s := z[nn - 3] * (z[nn - 5] / t)
			if s <= t {
				s = z[nn - 3] * (z[nn - 5] / (t * (1 + math.sqrt(1 + s / t))))
			} else {
				s = z[nn - 3] * (z[nn - 5] / (t + math.sqrt(t) * math.sqrt(t + s)))
			}
			t = z[nn - 7] + (s + z[nn - 5])
			z[nn - 3] *= z[nn - 7] / t
			z[nn - 7] = t
		}
		z[4 * (st.n0 + 1) - 8] = z[nn - 7] + st.sigma
		z[4 * (st.n0 + 1) - 4] = z[nn - 3] + st.sigma
		st.n0 -= 2
	}
	if st.pp == 2 {
		st.pp = 0
	}
	// Reverse the qd-array, if warranted.
	if st.dmin <= 0 || st.n0 < n0in {
		if dqds_cbias * z[4 * (st.i0 + 1) + st.pp - 4] < z[4 * (st.n0 + 1) + st.pp - 4] {
			ipn4_out := 4 * (st.i0 + st.n0 + 2)
			for j4loop := 4 * (st.i0 + 1); j4loop <= 2 * ((st.i0 + 1) + (st.n0 + 1) - 1); j4loop += 4 {
				ipn4 := ipn4_out - 1
				j4 := j4loop - 1
				z[j4 - 3], z[ipn4 - j4 - 4] = z[ipn4 - j4 - 4], z[j4 - 3]
				z[j4 - 2], z[ipn4 - j4 - 3] = z[ipn4 - j4 - 3], z[j4 - 2]
				z[j4 - 1], z[ipn4 - j4 - 6] = z[ipn4 - j4 - 6], z[j4 - 1]
				z[j4], z[ipn4 - j4 - 5] = z[ipn4 - j4 - 5], z[j4]
			}
			if st.n0 - st.i0 <= 4 {
				z[4 * (st.n0 + 1) + st.pp - 2] = z[4 * (st.i0 + 1) + st.pp - 2]
				z[4 * (st.n0 + 1) - st.pp - 1] = z[4 * (st.i0 + 1) - st.pp - 1]
			}
			st.dmin2 = math.min(st.dmin2, z[4 * (st.i0 + 1) - st.pp - 2])
			z[4 * (st.n0 + 1) + st.pp - 2] = math.min(math.min(z[4 * (st.n0 + 1) + st.pp - 2],
				z[4 * (st.i0 + 1) + st.pp - 2]), z[4 * (st.i0 + 1) + st.pp + 2])
			z[4 * (st.n0 + 1) - st.pp - 1] = math.min(math.min(z[4 * (st.n0 + 1) - st.pp - 1],
				z[4 * (st.i0 + 1) - st.pp - 1]), z[4 * (st.i0 + 1) - st.pp + 3])
			st.qmax = math.max(math.max(st.qmax, z[4 * (st.i0 + 1) + st.pp - 4]), z[4 * (st.i0 + 1) + st.pp])
			st.dmin = neg_zero
		}
	}
	// Choose a shift.
	st.dlasq4(z, n0in)
	// Call dqds until dmin > 0.
	mut done := false
	for {
		st.dlasq5(mut z)
		st.n_div += st.n0 - st.i0 + 2
		st.iter++
		// Check status.
		if st.dmin >= 0 && st.dmin1 >= 0 {
			// Success.
			done = true
			break
		} else if st.dmin < 0 && st.dmin1 > 0 && z[4 * st.n0 - st.pp - 1] < tol * (st.sigma + st.dn1) && math.abs(st.dn) < tol * st.sigma {
			// Convergence hidden by negative dn.
			z[4 * st.n0 - st.pp + 1] = 0
			st.dmin = 0
			done = true
			break
		} else if st.dmin < 0 {
			// Tau too big. Select new tau and try again.
			st.n_fail++
			if st.ttype < -22 {
				// Failed twice. Play it safe.
				st.tau = 0
			} else if st.dmin1 > 0 {
				// Late failure. Gives excellent shift.
				st.tau = (st.tau + st.dmin) * (1 - 2 * eps)
				st.ttype -= 11
			} else {
				// Early failure. Divide by 4.
				st.tau = st.tau / 4
				st.ttype -= 12
			}
		} else if math.is_nan(st.dmin) {
			// NaN.
			if st.tau == 0 {
				break
			}
			st.tau = 0
		} else {
			// Possible underflow. Play it safe.
			break
		}
	}
	if !done {
		// Risk of underflow.
		st.dlasq6(mut z)
		st.n_div += st.n0 - st.i0 + 2
		st.iter++
		st.tau = 0
	}
	if st.tau < st.sigma {
		st.desig += st.tau
		t = st.sigma + st.desig
		st.desig -= t - st.sigma
	} else {
		t = st.sigma + st.tau
		st.desig += st.sigma - (t - st.tau)
	}
	st.sigma = t
}

// dlasq4 computes an approximation tau to the smallest eigenvalue using
// values of d from the previous transform.
fn (mut st Dqds) dlasq4(z []f64, n0in int) {
	cnst1 := 0.563
	cnst2 := 1.01
	cnst3 := 1.05
	cnstthird := 0.333
	if st.dmin <= 0 {
		st.tau = -st.dmin
		st.ttype = -1
		return
	}
	nn := 4 * (st.n0 + 1) + st.pp - 1
	mut s := math.nan()
	i0 := st.i0
	n0 := st.n0
	pp := st.pp
	dmin := st.dmin
	dmin1 := st.dmin1
	dmin2 := st.dmin2
	dn := st.dn
	dn1 := st.dn1
	dn2 := st.dn2
	if n0in == n0 {
		// No eigenvalues deflated.
		if dmin == dn || dmin == dn1 {
			mut b1 := math.sqrt(z[nn - 3]) * math.sqrt(z[nn - 5])
			mut b2 := math.sqrt(z[nn - 7]) * math.sqrt(z[nn - 9])
			mut a2 := z[nn - 7] + z[nn - 5]
			// Cases 2 and 3.
			if dmin == dn && dmin1 == dn1 {
				gap2 := dmin2 - a2 - dmin2 / 4
				mut gap1 := 0.0
				if gap2 > 0 && gap2 > b2 {
					gap1 = a2 - dn - (b2 / gap2) * b2
				} else {
					gap1 = a2 - dn - (b1 + b2)
				}
				if gap1 > 0 && gap1 > b1 {
					s = math.max(dn - (b1 / gap1) * b1, 0.5 * dmin)
					st.ttype = -2
				} else {
					s = 0
					if dn > b1 {
						s = dn - b1
					}
					if a2 > b1 + b2 {
						s = math.min(s, a2 - (b1 + b2))
					}
					s = math.max(s, cnstthird * dmin)
					st.ttype = -3
				}
			} else {
				// Case 4.
				st.ttype = -4
				s = dmin / 4
				mut gam := 0.0
				mut np := 0
				if dmin == dn {
					gam = dn
					a2 = 0
					if z[nn - 5] > z[nn - 7] {
						return
					}
					b2 = z[nn - 5] / z[nn - 7]
					np = nn - 9
				} else {
					np = nn - 2 * pp
					gam = dn1
					if z[np - 4] > z[np - 2] {
						return
					}
					a2 = z[np - 4] / z[np - 2]
					if z[nn - 9] > z[nn - 11] {
						return
					}
					b2 = z[nn - 9] / z[nn - 11]
					np = nn - 13
				}
				// Approximate contribution to norm squared from i < nn-1.
				a2 += b2
				for i4loop := np + 1; i4loop >= 4 * (i0 + 1) - 1 + pp; i4loop -= 4 {
					i4 := i4loop - 1
					if b2 == 0 {
						break
					}
					b1 = b2
					if z[i4] > z[i4 - 2] {
						return
					}
					b2 *= z[i4] / z[i4 - 2]
					a2 += b2
					if 100 * math.max(b2, b1) < a2 || cnst1 < a2 {
						break
					}
				}
				a2 *= cnst3
				// Rayleigh quotient residual bound.
				if a2 < cnst1 {
					s = gam * (1 - math.sqrt(a2)) / (1 + a2)
				}
			}
		} else if dmin == dn2 {
			// Case 5.
			st.ttype = -5
			s = dmin / 4
			// Compute contribution to norm squared from i > nn-2.
			np := nn - 2 * pp
			mut b1 := z[np - 2]
			mut b2 := z[np - 6]
			gam := dn2
			if z[np - 8] > b2 || z[np - 4] > b1 {
				return
			}
			mut a2 := (z[np - 8] / b2) * (1 + z[np - 4] / b1)
			// Approximate contribution to norm squared from i < nn-2.
			if n0 - i0 > 2 {
				b2 = z[nn - 13] / z[nn - 15]
				a2 += b2
				for i4loop := (nn + 1) - 17; i4loop >= 4 * (i0 + 1) - 1 + pp; i4loop -= 4 {
					i4 := i4loop - 1
					if b2 == 0 {
						break
					}
					b1 = b2
					if z[i4] > z[i4 - 2] {
						return
					}
					b2 *= z[i4] / z[i4 - 2]
					a2 += b2
					if 100 * math.max(b2, b1) < a2 || cnst1 < a2 {
						break
					}
				}
				a2 *= cnst3
			}
			if a2 < cnst1 {
				s = gam * (1 - math.sqrt(a2)) / (1 + a2)
			}
		} else {
			// Case 6, no information to guide us.
			if st.ttype == -6 {
				st.g += cnstthird * (1 - st.g)
			} else if st.ttype == -18 {
				st.g = cnstthird / 4
			} else {
				st.g = 1.0 / 4
			}
			s = st.g * dmin
			st.ttype = -6
		}
	} else if n0in == n0 + 1 {
		// One eigenvalue just deflated. Use dmin1, dn1 for dmin and dn.
		if dmin1 == dn1 && dmin2 == dn2 {
			// Cases 7 and 8.
			st.ttype = -7
			s = cnstthird * dmin1
			if z[nn - 5] > z[nn - 7] {
				return
			}
			mut b1 := z[nn - 5] / z[nn - 7]
			mut b2 := b1
			if b2 != 0 {
				for i4loop := 4 * (n0 + 1) - 9 + pp; i4loop >= 4 * (i0 + 1) - 1 + pp; i4loop -= 4 {
					i4 := i4loop - 1
					a2 := b1
					if z[i4] > z[i4 - 2] {
						return
					}
					b1 *= z[i4] / z[i4 - 2]
					b2 += b1
					if 100 * math.max(b1, a2) < b2 {
						break
					}
				}
			}
			b2 = math.sqrt(cnst3 * b2)
			a2 := dmin1 / (1 + b2 * b2)
			gap2 := 0.5 * dmin2 - a2
			if gap2 > 0 && gap2 > b2 * a2 {
				s = math.max(s, a2 * (1 - cnst2 * a2 * (b2 / gap2) * b2))
			} else {
				s = math.max(s, a2 * (1 - cnst2 * b2))
				st.ttype = -8
			}
		} else {
			// Case 9.
			s = dmin1 / 4
			if dmin1 == dn1 {
				s = 0.5 * dmin1
			}
			st.ttype = -9
		}
	} else if n0in == n0 + 2 {
		// Two eigenvalues deflated. Use dmin2, dn2 for dmin and dn.
		if dmin2 == dn2 && 2 * z[nn - 5] < z[nn - 7] {
			st.ttype = -10
			s = cnstthird * dmin2
			if z[nn - 5] > z[nn - 7] {
				return
			}
			mut b1 := z[nn - 5] / z[nn - 7]
			mut b2 := b1
			if b2 != 0 {
				for i4loop := 4 * (n0 + 1) - 9 + pp; i4loop >= 4 * (i0 + 1) - 1 + pp; i4loop -= 4 {
					i4 := i4loop - 1
					if z[i4] > z[i4 - 2] {
						return
					}
					b1 *= z[i4] / z[i4 - 2]
					b2 += b1
					if 100 * b1 < b2 {
						break
					}
				}
			}
			b2 = math.sqrt(cnst3 * b2)
			a2 := dmin2 / (1 + b2 * b2)
			gap2 := z[nn - 7] + z[nn - 9] - math.sqrt(z[nn - 11]) * math.sqrt(z[nn - 9]) - a2
			if gap2 > 0 && gap2 > b2 * a2 {
				s = math.max(s, a2 * (1 - cnst2 * a2 * (b2 / gap2) * b2))
			} else {
				s = math.max(s, a2 * (1 - cnst2 * b2))
			}
		} else {
			s = dmin2 / 4
			st.ttype = -11
		}
	} else if n0in > n0 + 2 {
		// Case 12, more than two eigenvalues deflated. No information.
		s = 0
		st.ttype = -12
	}
	st.tau = s
}

// dlasq5 computes one dqds transform in ping-pong form: one version for
// pp = 0 and one for pp = 1, with an optional shift tau.
fn (mut st Dqds) dlasq5(mut z []f64) {
	i0 := st.i0
	n0 := st.n0
	pp := st.pp
	if n0 - i0 - 1 <= 0 {
		return
	}
	eps := dlamch_p
	dthresh := eps * (st.sigma + st.tau)
	if st.tau < dthresh * 0.5 {
		st.tau = 0
	}
	tau := st.tau
	mut j4 := 0
	mut emin := 0.0
	mut dmin := 0.0
	mut dmin1 := 0.0
	mut dmin2 := 0.0
	mut dn := 0.0
	mut dnm1 := 0.0
	mut dnm2 := 0.0
	if tau != 0 {
		j4 = 4 * i0 + pp
		emin = z[j4 + 4]
		mut d := z[j4] - tau
		dmin = d
		if pp == 0 {
			for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
				j4l := j4loop - 1
				z[j4l - 2] = d + z[j4l - 1]
				tmp := z[j4l + 1] / z[j4l - 2]
				d = d * tmp - tau
				dmin = math.min(dmin, d)
				z[j4l] = z[j4l - 1] * tmp
				emin = math.min(z[j4l], emin)
			}
		} else {
			for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
				j4l := j4loop - 1
				z[j4l - 3] = d + z[j4l]
				tmp := z[j4l + 2] / z[j4l - 3]
				d = d * tmp - tau
				dmin = math.min(dmin, d)
				z[j4l - 1] = z[j4l] * tmp
				emin = math.min(z[j4l - 1], emin)
			}
		}
		// Unroll the last two steps.
		dnm2 = d
		dmin2 = dmin
		j4 = 4 * ((n0 + 1) - 2) - pp - 1
		mut j4p2 := j4 + 2 * pp - 1
		z[j4 - 2] = dnm2 + z[j4p2]
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dnm1 = z[j4p2 + 2] * (dnm2 / z[j4 - 2]) - tau
		dmin = math.min(dmin, dnm1)
		dmin1 = dmin
		j4 += 4
		j4p2 = j4 + 2 * pp - 1
		z[j4 - 2] = dnm1 + z[j4p2]
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dn = z[j4p2 + 2] * (dnm1 / z[j4 - 2]) - tau
		dmin = math.min(dmin, dn)
	} else {
		// This is the version that sets d's to zero if they are small enough.
		j4 = 4 * (i0 + 1) + pp - 4
		emin = z[j4 + 4]
		mut d := z[j4] - tau
		dmin = d
		if pp == 0 {
			for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
				j4l := j4loop - 1
				z[j4l - 2] = d + z[j4l - 1]
				tmp := z[j4l + 1] / z[j4l - 2]
				d = d * tmp - tau
				if d < dthresh {
					d = 0
				}
				dmin = math.min(dmin, d)
				z[j4l] = z[j4l - 1] * tmp
				emin = math.min(z[j4l], emin)
			}
		} else {
			for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
				j4l := j4loop - 1
				z[j4l - 3] = d + z[j4l]
				tmp := z[j4l + 2] / z[j4l - 3]
				d = d * tmp - tau
				if d < dthresh {
					d = 0
				}
				dmin = math.min(dmin, d)
				z[j4l - 1] = z[j4l] * tmp
				emin = math.min(z[j4l - 1], emin)
			}
		}
		// Unroll the last two steps.
		dnm2 = d
		dmin2 = dmin
		j4 = 4 * ((n0 + 1) - 2) - pp - 1
		mut j4p2 := j4 + 2 * pp - 1
		z[j4 - 2] = dnm2 + z[j4p2]
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dnm1 = z[j4p2 + 2] * (dnm2 / z[j4 - 2]) - tau
		dmin = math.min(dmin, dnm1)
		dmin1 = dmin
		j4 += 4
		j4p2 = j4 + 2 * pp - 1
		z[j4 - 2] = dnm1 + z[j4p2]
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dn = z[j4p2 + 2] * (dnm1 / z[j4 - 2]) - tau
		dmin = math.min(dmin, dn)
	}
	z[j4 + 2] = dn
	z[4 * (n0 + 1) - pp - 1] = emin
	st.dmin = dmin
	st.dmin1 = dmin1
	st.dmin2 = dmin2
	st.dn = dn
	st.dn1 = dnm1
	st.dn2 = dnm2
}

// dlasq6 computes one dqd (shift equal to zero) transform in ping-pong form,
// with protection against underflow and overflow.
fn (mut st Dqds) dlasq6(mut z []f64) {
	i0 := st.i0
	n0 := st.n0
	pp := st.pp
	if n0 - i0 - 1 <= 0 {
		return
	}
	safmin := dlamch_s
	mut j4 := 4 * (i0 + 1) + pp - 4
	mut emin := z[j4 + 4]
	mut d := z[j4]
	mut dmin := d
	mut dmin1 := 0.0
	mut dmin2 := 0.0
	mut dn := 0.0
	mut dnm1 := 0.0
	mut dnm2 := 0.0
	if pp == 0 {
		for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
			j4l := j4loop - 1
			z[j4l - 2] = d + z[j4l - 1]
			if z[j4l - 2] == 0 {
				z[j4l] = 0
				d = z[j4l + 1]
				dmin = d
				emin = 0
			} else if safmin * z[j4l + 1] < z[j4l - 2] && safmin * z[j4l - 2] < z[j4l + 1] {
				tmp := z[j4l + 1] / z[j4l - 2]
				z[j4l] = z[j4l - 1] * tmp
				d *= tmp
			} else {
				z[j4l] = z[j4l + 1] * (z[j4l - 1] / z[j4l - 2])
				d = z[j4l + 1] * (d / z[j4l - 2])
			}
			dmin = math.min(dmin, d)
			emin = math.min(emin, z[j4l])
		}
	} else {
		for j4loop := 4 * (i0 + 1); j4loop <= 4 * ((n0 + 1) - 3); j4loop += 4 {
			j4l := j4loop - 1
			z[j4l - 3] = d + z[j4l]
			if z[j4l - 3] == 0 {
				z[j4l - 1] = 0
				d = z[j4l + 2]
				dmin = d
				emin = 0
			} else if safmin * z[j4l + 2] < z[j4l - 3] && safmin * z[j4l - 3] < z[j4l + 2] {
				tmp := z[j4l + 2] / z[j4l - 3]
				z[j4l - 1] = z[j4l] * tmp
				d *= tmp
			} else {
				z[j4l - 1] = z[j4l + 2] * (z[j4l] / z[j4l - 3])
				d = z[j4l + 2] * (d / z[j4l - 3])
			}
			dmin = math.min(dmin, d)
			emin = math.min(emin, z[j4l - 1])
		}
	}
	// Unroll the last two steps.
	dnm2 = d
	dmin2 = dmin
	j4 = 4 * (n0 - 1) - pp - 1
	mut j4p2 := j4 + 2 * pp - 1
	z[j4 - 2] = dnm2 + z[j4p2]
	if z[j4 - 2] == 0 {
		z[j4] = 0
		dnm1 = z[j4p2 + 2]
		dmin = dnm1
		emin = 0
	} else if safmin * z[j4p2 + 2] < z[j4 - 2] && safmin * z[j4 - 2] < z[j4p2 + 2] {
		tmp := z[j4p2 + 2] / z[j4 - 2]
		z[j4] = z[j4p2] * tmp
		dnm1 = dnm2 * tmp
	} else {
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dnm1 = z[j4p2 + 2] * (dnm2 / z[j4 - 2])
	}
	dmin = math.min(dmin, dnm1)
	dmin1 = dmin
	j4 += 4
	j4p2 = j4 + 2 * pp - 1
	z[j4 - 2] = dnm1 + z[j4p2]
	if z[j4 - 2] == 0 {
		z[j4] = 0
		dn = z[j4p2 + 2]
		dmin = dn
		emin = 0
	} else if safmin * z[j4p2 + 2] < z[j4 - 2] && safmin * z[j4 - 2] < z[j4p2 + 2] {
		tmp := z[j4p2 + 2] / z[j4 - 2]
		z[j4] = z[j4p2] * tmp
		dn = dnm1 * tmp
	} else {
		z[j4] = z[j4p2 + 2] * (z[j4p2] / z[j4 - 2])
		dn = z[j4p2 + 2] * (dnm1 / z[j4 - 2])
	}
	dmin = math.min(dmin, dn)
	z[j4 + 2] = dn
	z[4 * (n0 + 1) - pp - 1] = emin
	st.dmin = dmin
	st.dmin1 = dmin1
	st.dmin2 = dmin2
	st.dn = dn
	st.dn1 = dnm1
	st.dn2 = dnm2
}
