module lapack64

import math

// dlasdt creates a tree of subproblems for bidiagonal divide and conquer.
//
// n is the number of diagonal elements of the bidiagonal matrix and msub the
// maximum size of a leaf subproblem. On exit lvl is the number of levels of
// the tree, nd the number of nodes, and inode, ndiml and ndimr (each of length
// at least nd) hold, for every node, the 1-based index of its centre row and
// the dimensions of its left and right subproblems. Nodes are numbered level
// by level, the root being node 0.
//
// This is a port of the reference LAPACK routine DLASDT.
//
// dlasdt is an internal routine. It is exported for testing purposes.
pub fn dlasdt(n int, mut inode []int, mut ndiml []int, mut ndimr []int, msub int) (int, int) {
	maxn := math.max(1, n)
	temp := math.log(f64(maxn) / f64(msub + 1)) / math.log(2.0)
	lvl := int(temp) + 1

	i := n / 2
	inode[0] = i + 1
	ndiml[0] = i
	ndimr[0] = n - i - 1
	mut il := -1
	mut ir := 0
	mut llst := 1
	for _ in 1 .. lvl {
		for k in 0 .. llst {
			il += 2
			ir += 2
			ncrnt := llst - 1 + k
			ndiml[il] = ndiml[ncrnt] / 2
			ndimr[il] = ndiml[ncrnt] - ndiml[il] - 1
			inode[il] = inode[ncrnt] - ndimr[il] - 1
			ndiml[ir] = ndimr[ncrnt] / 2
			ndimr[ir] = ndimr[ncrnt] - ndiml[ir] - 1
			inode[ir] = inode[ncrnt] + ndiml[ir] + 1
		}
		llst *= 2
	}
	return lvl, llst * 2 - 1
}
