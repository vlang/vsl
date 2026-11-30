module main

import time
import vsl.ml
import vsl.metrics

const fixture_seed = u64(20261129)
const samples = 512
const features = 8
const repetitions = 20
const warmups = 3

struct Fixture {
mut:
	state u64 = fixture_seed
}

fn next_u64(mut fixture Fixture) u64 {
	fixture.state += 0x9e3779b97f4a7c15
	mut z := fixture.state
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ^ (z >> 27)) * 0x94d049bb133111eb
	return z ^ (z >> 31)
}

fn next_uniform(mut fixture Fixture) f64 {
	return f64(next_u64(mut fixture) >> 11) / 9007199254740992.0 * 2.0 - 1.0
}

fn build_fixture() ([][]f64, []f64) {
	mut fixture := Fixture{}
	mut x := [][]f64{len: samples, init: []f64{len: features}}
	mut y := []f64{len: samples}
	for i in 0 .. samples {
		for j in 0 .. features {
			x[i][j] = next_uniform(mut fixture)
		}
		mut value := 1.25
		for j in 0 .. features {
			value += x[i][j] * (f64(j % 5) - 2.0)
		}
		y[i] = value
	}
	return x, y
}

// build_model copies the fixture into ml.Data and builds the observer once;
// both are outside the timed region, matching the NumPy baseline's design.
fn build_model(x [][]f64, y []f64) !&ml.LinReg {
	mut data := ml.Data.from_raw_xy_sep(x, y)!
	return ml.LinReg.new(mut data, 'benchmark')
}

fn main() {
	setup_start := time.sys_mono_now()
	x, y := build_fixture()
	mut model := build_model(x, y) or {
		eprintln('fit failed: ${err}')
		exit(1)
	}
	setup_ms := f64(time.sys_mono_now() - setup_start) / 1e6
	// Verify comparable outputs before timing, as required by the benchmark methodology.
	model.train()
	mut predictions := []f64{len: samples}
	for i, row in x {
		predictions[i] = model.predict(row)
	}
	mse := metrics.mean_squared_error(y, predictions) or {
		eprintln('metric failed: ${err}')
		exit(1)
	}
	if mse > 1e-18 {
		eprintln('fixture verification failed: mse=${mse}')
		exit(1)
	}
	for _ in 0 .. warmups {
		model.train()
	}
	// Only the solve is timed: setup, verification, and warmups are excluded.
	start := time.sys_mono_now()
	for _ in 0 .. repetitions {
		model.train()
	}
	elapsed_ms := f64(time.sys_mono_now() - start) / 1e6

	backend := $if vsl_blas_cblas {
		'openblas-cblas'
	} $else $if vsl_blas_generic_cblas {
		'generic-cblas'
	} $else {
		'pure-v'
	}
	println('implementation=vsl.ml.LinReg')
	println('backend=${backend}')
	println('fixture_seed=${fixture_seed}')
	println('shape=${samples}x${features}')
	println('warmups=${warmups}')
	println('repetitions=${repetitions}')
	println('setup_ms=${setup_ms:.6f}')
	println('verification_mse=${mse:.3e}')
	println('mean_fit_ms=${elapsed_ms / f64(repetitions):.6f}')
	println('theta=${model.params.access_thetas()}')
}
