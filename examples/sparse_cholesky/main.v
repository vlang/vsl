module main

import vsl.la

fn main() {
	// A = [[2,-1,0], [-1,2,-1], [0,-1,2]] is symmetric positive definite.
	mut entries := la.Triplet.new[f64](3, 3, 7)
	entries.put(0, 0, 2.0) or {
		eprintln('assembly failed: ${err}')
		return
	}
	entries.put(0, 1, -1.0)!
	entries.put(1, 0, -1.0)!
	entries.put(1, 1, 2.0)!
	entries.put(1, 2, -1.0)!
	entries.put(2, 1, -1.0)!
	entries.put(2, 2, 2.0)!
	matrix := entries.to_csr() or {
		eprintln('CSR conversion failed: ${err}')
		return
	}
	factor := matrix.factorize_cholesky() or {
		eprintln('factorization failed: ${err}')
		return
	}
	solutions := factor.solve_many([[f64(1.0), 2.0, 3.0], [f64(1.0), 0.0, 0.0]]) or {
		eprintln('solve failed: ${err}')
		return
	}
	for i, solution in solutions {
		product := matrix.matvec(solution) or {
			eprintln('matvec failed: ${err}')
			return
		}
		println('rhs ${i}: x=${solution}, A*x=${product}')
	}
}
