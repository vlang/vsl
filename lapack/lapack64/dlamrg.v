module lapack64

// dlamrg creates a permutation list that merges the entries of two
// independently sorted sets a[0..n1) and a[n1..n1+n2) into a single set sorted
// in ascending order.
//
// dtrd1 and dtrd2 are the strides (1 or -1) with which the first and second
// subsets are to be traversed to obtain them in ascending order: 1 means the
// subset is sorted ascending, -1 means it is sorted descending. On exit index
// holds the 1-based positions in a that put a into ascending order, so the
// i-th smallest entry is a[index[i]-1].
//
// This is a Go/V port of the reference LAPACK routine DLAMRG.
//
// dlamrg is an internal routine. It is exported for testing purposes.
pub fn dlamrg(n1 int, n2 int, a []f64, dtrd1 int, dtrd2 int, mut index []int) {
	if n1 < 0 {
		panic(n_lt0)
	}
	if n2 < 0 {
		panic(n_lt0)
	}
	if dtrd1 != 1 && dtrd1 != -1 {
		panic('lapack: bad stride dtrd1')
	}
	if dtrd2 != 1 && dtrd2 != -1 {
		panic('lapack: bad stride dtrd2')
	}
	if n1 + n2 == 0 {
		return
	}
	if a.len < n1 + n2 {
		panic(short_a)
	}
	if index.len < n1 + n2 {
		panic('lapack: index too short')
	}
	mut ind1 := if dtrd1 > 0 { 1 } else { n1 }
	mut ind2 := if dtrd2 > 0 { 1 + n1 } else { n1 + n2 }
	mut rem1 := n1
	mut rem2 := n2
	mut i := 0
	for rem1 > 0 && rem2 > 0 {
		if a[ind1 - 1] <= a[ind2 - 1] {
			index[i] = ind1
			i++
			ind1 += dtrd1
			rem1--
		} else {
			index[i] = ind2
			i++
			ind2 += dtrd2
			rem2--
		}
	}
	for rem1 > 0 {
		index[i] = ind1
		i++
		ind1 += dtrd1
		rem1--
	}
	for rem2 > 0 {
		index[i] = ind2
		i++
		ind2 += dtrd2
		rem2--
	}
}
