module lapack64

import math
import vsl.blas

// dgebal_cm balances a general real n×n column-major matrix A (LAPACK DGEBAL,
// BSD-3-Clause, University of Tennessee et al.). job is one of balance_none,
// permute, scale and permute_scale, as in dgebal.
//
// It returns the 1-based indices (ilo, ihi) such that A[i,j] = 0 if i > j and
// 1 <= j < ilo or ihi < i <= n. scale (length n) holds the permutation
// indices (1-based, as float64) for the rows and columns outside ilo:ihi and
// the scaling factors for those inside.
//
// Unlike dgebal, which follows the row-major gonum convention, this routine
// uses the column-major layout of the rest of the pure-V eigenvalue driver.
pub fn dgebal_cm(job BalanceJob, n int, mut a []f64, lda int, mut scale []f64) (int, int) {
	if n == 0 {
		return 1, 0
	}
	if job == .balance_none {
		for i in 0 .. n {
			scale[i] = 1
		}
		return 1, n
	}
	mut k := 0 // 0-based first active index
	mut l := n - 1 // 0-based last active index
	if job != .scale {
		// Permutation to isolate eigenvalues if possible. Search for rows
		// isolating an eigenvalue and push them down.
		mut found := true
		for found {
			found = false
			mut j := l
			for j >= 0 {
				mut isolated := true
				for i in 0 .. l + 1 {
					if i != j && a[j + i * lda] != 0 {
						isolated = false
						break
					}
				}
				if isolated {
					scale[l] = f64(j + 1)
					if j != l {
						swap_cols_cm(mut a, lda, j, l, 0, l + 1)
						swap_rows_cm(mut a, lda, j, l, k, n)
					}
					if l == 0 {
						return 1, 1
					}
					l--
					found = true
					break
				}
				j--
			}
		}
		// Search for columns isolating an eigenvalue and push them left.
		found = true
		for found {
			found = false
			for j in k .. l + 1 {
				mut isolated := true
				for i in k .. l + 1 {
					if i != j && a[i + j * lda] != 0 {
						isolated = false
						break
					}
				}
				if isolated {
					scale[k] = f64(j + 1)
					if j != k {
						swap_cols_cm(mut a, lda, j, k, 0, l + 1)
						swap_rows_cm(mut a, lda, j, k, k, n)
					}
					k++
					found = true
					break
				}
			}
		}
	}
	for i in k .. l + 1 {
		scale[i] = 1
	}
	if job == .permute {
		return k + 1, l + 1
	}
	// Balance the submatrix in rows k to l. Iterative loop for norm reduction.
	sclfac := 2.0
	factor := 0.95
	sfmin1 := dlamch_s / dlamch_p
	sfmax1 := 1.0 / sfmin1
	sfmin2 := sfmin1 * sclfac
	sfmax2 := 1.0 / sfmin2
	mut noconv := true
	for noconv {
		noconv = false
		for i in k .. l + 1 {
			mut c := blas.dnrm2(l - k + 1, a[k + i * lda..], 1)
			mut r := blas.dnrm2(l - k + 1, a[i + k * lda..], lda)
			ica := blas.idamax(l + 1, a[i * lda..], 1)
			mut ca := math.abs(a[ica + i * lda])
			ira := blas.idamax(n - k, a[i + k * lda..], lda)
			mut ra := math.abs(a[i + (ira + k) * lda])
			// Guard against zero c or r due to underflow.
			if c == 0 || r == 0 {
				continue
			}
			mut g := r / sclfac
			mut f := 1.0
			s := c + r
			for c < g && math.max(f, math.max(c, ca)) < sfmax2
				&& math.min(r, math.min(g, ra)) > sfmin2 {
				if math.is_nan(c + f + ca + r + g + ra) {
					return -3, -3
				}
				f *= sclfac
				c *= sclfac
				ca *= sclfac
				r /= sclfac
				g /= sclfac
				ra /= sclfac
			}
			g = c / sclfac
			for g >= r && math.max(r, ra) < sfmax2
				&& math.min(math.min(f, c), math.min(g, ca)) > sfmin2 {
				f /= sclfac
				c /= sclfac
				g /= sclfac
				ca /= sclfac
				r *= sclfac
				ra *= sclfac
			}
			// Now balance.
			if c + r >= factor * s {
				continue
			}
			if f < 1 && scale[i] < 1 {
				if f * scale[i] <= sfmin1 {
					continue
				}
			}
			if f > 1 && scale[i] > 1 {
				if scale[i] >= sfmax1 / f {
					continue
				}
			}
			g = 1.0 / f
			scale[i] *= f
			noconv = true
			for jj in k .. n {
				a[i + jj * lda] *= g
			}
			for ii in 0 .. l + 1 {
				a[ii + i * lda] *= f
			}
		}
	}
	return k + 1, l + 1
}

fn swap_cols_cm(mut a []f64, lda int, c1 int, c2 int, r0 int, r1 int) {
	for i in r0 .. r1 {
		t := a[i + c1 * lda]
		a[i + c1 * lda] = a[i + c2 * lda]
		a[i + c2 * lda] = t
	}
}

fn swap_rows_cm(mut a []f64, lda int, r1 int, r2 int, c0 int, c1 int) {
	for j in c0 .. c1 {
		t := a[r1 + j * lda]
		a[r1 + j * lda] = a[r2 + j * lda]
		a[r2 + j * lda] = t
	}
}

// dgebak_cm forms the right or the left eigenvectors of the original matrix
// by back-transforming those of the matrix balanced by dgebal_cm (LAPACK
// DGEBAK). v is the n×m column-major matrix of eigenvectors; ilo, ihi and
// scale are the outputs of dgebal_cm. right selects right eigenvectors,
// otherwise left eigenvectors are transformed.
pub fn dgebak_cm(job BalanceJob, right bool, n int, ilo int, ihi int, scale []f64, m int, mut v []f64, ldv int) {
	if n == 0 || m == 0 || job == .balance_none {
		return
	}
	if ilo != ihi && (job == .scale || job == .permute_scale) {
		for i in ilo - 1 .. ihi {
			s := if right { scale[i] } else { 1.0 / scale[i] }
			for j in 0 .. m {
				v[i + j * ldv] *= s
			}
		}
	}
	if job == .permute || job == .permute_scale {
		for ii in 1 .. n + 1 {
			mut i := ii
			if i >= ilo && i <= ihi {
				continue
			}
			if i < ilo {
				i = ilo - ii
			}
			k := int(scale[i - 1])
			if k == i {
				continue
			}
			for j in 0 .. m {
				t := v[i - 1 + j * ldv]
				v[i - 1 + j * ldv] = v[k - 1 + j * ldv]
				v[k - 1 + j * ldv] = t
			}
		}
	}
}
