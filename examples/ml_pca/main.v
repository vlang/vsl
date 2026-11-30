module main

import vsl.ml

fn main() {
	mut model := ml.PCA.new(1) or {
		eprintln('could not create PCA: ${err}')
		return
	}
	data := [
		[1.0, 1.0],
		[1.5, 2.0],
		[2.0, 2.5],
		[2.5, 3.5],
		[3.0, 4.0],
	]
	scores := model.fit_transform(data) or {
		eprintln('PCA fit failed: ${err}')
		return
	}
	reconstructed := model.inverse_transform(scores) or {
		eprintln('PCA inverse transform failed: ${err}')
		return
	}
	println('Mean: ${model.mean}')
	println('First component: ${model.components[0]}')
	println('Explained variance ratio: ${model.explained_variance_ratio}')
	for i, score in scores {
		println('sample ${i}: score=${score[0]:.6f}, reconstruction=${reconstructed[i]}')
	}
}
