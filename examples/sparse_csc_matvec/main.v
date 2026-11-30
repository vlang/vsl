module main

import vsl.la

fn main() {
	mut entries := la.Triplet.new[f64](3, 4, 7)
	entries.put(0, 0, 2.0) or {
		eprintln('assembly failed: ${err}')
		return
	}
	entries.put(1, 0, -1.0)!
	entries.put(1, 2, 3.0)!
	entries.put(2, 1, 4.0)!
	entries.put(2, 2, -2.0)!
	entries.put(0, 3, 5.0)!
	entries.put(2, 3, 1.0)!
	matrix := entries.to_cc()
	rows, columns := matrix.size()
	println('CSC matrix: ${rows}x${columns}, nnz=${matrix.nnz()}')

	vector := [f64(1.0), 2.0, -1.0, 0.5]
	product := matrix.matvec(vector) or {
		eprintln('matvec failed: ${err}')
		return
	}
	println('A*x: ${product}')

	dual := [f64(1.0), -2.0, 3.0]
	transposed := matrix.rmatvec(dual) or {
		eprintln('rmatvec failed: ${err}')
		return
	}
	println('A^T*y: ${transposed}')
}
