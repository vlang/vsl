module lapack64

// dlasd0 computes the singular values of a real upper bidiagonal n×m matrix B
// (m = n+sqre) with diagonal d and off-diagonal e, and the singular vectors,
// using the divide and conquer method.
//
// On entry u (n×n, leading dimension ldu) and vt (m×m, leading dimension
// ldvt) must be initialised to identity matrices; on exit they hold the left
// and right singular vectors of B, i.e. B = U*diag(d)*VT with d in
// ascending order within each merged subproblem (the entries of d are the
// singular values but not necessarily sorted; callers sort them). Subproblems
// of at most smlsiz rows are solved directly with dlasdq. e has length n-1+sqre.
//
// The returned info is 0 on success, -i if the i-th argument had an illegal
// value and i > 0 if the singular value iteration did not converge (the
// error then lies in the subproblem or merge, see dlasdq and dlasd1).
//
// This is a port of the reference LAPACK routine DLASD0.
//
// dlasd0 is an internal routine. It is exported for testing purposes.
pub fn dlasd0(n int, sqre int, mut d []f64, mut e []f64, mut u []f64, ldu int, mut vt []f64, ldvt int, smlsiz int) int {
	if n < 0 {
		return -1
	}
	if sqre < 0 || sqre > 1 {
		return -2
	}
	m := n + sqre
	if ldu < n {
		return -6
	}
	if ldvt < m {
		return -8
	}
	if smlsiz < 3 {
		return -9
	}
	if n == 0 {
		return 0
	}
	mut dummy := []f64{len: 1}
	// If the matrix is small enough, solve it directly.
	if n <= smlsiz {
		return dlasdq(.upper_tri, sqre, n, m, n, 0, mut d, mut e, mut vt, ldvt, mut
			u, ldu, mut dummy, 1)
	}

	// Set up the computation tree.
	mut inode := []int{len: n + 1}
	mut ndiml := []int{len: n + 1}
	mut ndimr := []int{len: n + 1}
	mut idxq := []int{len: n + 1}
	nlvl, nd := dlasdt(n, mut inode, mut ndiml, mut ndimr, smlsiz)

	// For the nodes on the bottom level of the tree, solve their subproblems
	// by dlasdq.
	ndb1 := (nd + 1) / 2
	for i in ndb1 .. nd + 1 {
		// ic: centre row of each node, nl: number of rows of the left
		// subproblem, nr: number of rows of the right subproblem, nlf:
		// starting row of the left subproblem, nrf: starting row of the right
		// subproblem.
		i1 := i - 1
		ic := inode[i1]
		nl := ndiml[i1]
		nlp1 := nl + 1
		nr := ndimr[i1]
		nlf := ic - nl
		nrf := ic + 1
		mut sqrei := 1
		mut dl := unsafe { d[nlf - 1..] }
		mut el := unsafe { e[nlf - 1..] }
		mut vtl := unsafe { vt[(nlf - 1) + (nlf - 1) * ldvt..] }
		mut ul := unsafe { u[(nlf - 1) + (nlf - 1) * ldu..] }
		mut info := dlasdq(.upper_tri, sqrei, nl, nlp1, nl, 0, mut dl, mut el, mut vtl,
			ldvt, mut ul, ldu, mut dummy, 1)
		if info != 0 {
			return info
		}
		for j in 1 .. nl + 1 {
			idxq[nlf - 1 + j - 1] = j
		}
		if i == nd {
			sqrei = sqre
		} else {
			sqrei = 1
		}
		nrp1 := nr + sqrei
		mut dr := unsafe { d[nrf - 1..] }
		mut er := unsafe { e[nrf - 1..] }
		mut vtr := unsafe { vt[(nrf - 1) + (nrf - 1) * ldvt..] }
		mut ur := unsafe { u[(nrf - 1) + (nrf - 1) * ldu..] }
		info = dlasdq(.upper_tri, sqrei, nr, nrp1, nr, 0, mut dr, mut er, mut vtr, ldvt, mut
			ur, ldu, mut dummy, 1)
		if info != 0 {
			return info
		}
		for j in 1 .. nr + 1 {
			idxq[ic + j - 1] = j
		}
	}

	// Now conquer each subproblem bottom up.
	for lvl := nlvl; lvl >= 1; lvl-- {
		// Find the first node lf and last node ll on the current level lvl.
		mut lf := 1
		mut ll := 1
		if lvl != 1 {
			lf = 1 << (lvl - 1)
			ll = 2 * lf - 1
		}
		for i in lf .. ll + 1 {
			im1 := i - 1
			ic := inode[im1]
			nl := ndiml[im1]
			nr := ndimr[im1]
			nlf := ic - nl
			sqrei := if sqre == 0 && i == ll { sqre } else { 1 }
			alpha := d[ic - 1]
			beta := e[ic - 1]
			mut dn := unsafe { d[nlf - 1..] }
			mut un := unsafe { u[(nlf - 1) + (nlf - 1) * ldu..] }
			mut vtn := unsafe { vt[(nlf - 1) + (nlf - 1) * ldvt..] }
			mut iq := unsafe { idxq[nlf - 1..] }
			info := dlasd1(nl, nr, sqrei, mut dn, alpha, beta, mut un, ldu, mut vtn, ldvt, mut
				iq)
			if info != 0 {
				return info
			}
		}
	}
	return 0
}
