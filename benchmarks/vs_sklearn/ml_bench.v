// Matched estimator benchmark: VSL side of the scikit-learn comparison (vlang-science/vsl#529).
//
// Usage: ml_bench [linreg|logreg|kmeans|pca|all]
//
// Every case builds the deterministic fixture documented in README.md (splitmix64
// stream, identical in sklearn_baseline.py), fits once and verifies convergence, then
// times repeated fits. Fixture generation, ml.Data copying and model construction are
// outside the timed region. Output is one `VSLBENCH {json}` line per case.
module main

import math
import os
import time
import vsl.benchmarks.util as bu
import vsl.ml

const suite = 'ml'
const seed = u64(20261130)
const warmups = 2

struct Rng {
mut:
	state u64 = seed
}

fn (mut g Rng) next_u64() u64 {
	g.state += 0x9e3779b97f4a7c15
	mut z := g.state
	z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ^ (z >> 27)) * 0x94d049bb133111eb
	return z ^ (z >> 31)
}

// uniform returns a value in [-1, 1).
fn (mut g Rng) uniform() f64 {
	return f64(g.next_u64() >> 11) / 9007199254740992.0 * 2.0 - 1.0
}

fn now_ms() f64 {
	return f64(time.sys_mono_now()) / 1_000_000.0
}

fn backend() string {
	return $if vsl_blas_cblas {
		'openblas-cblas'
	} $else $if vsl_blas_generic_cblas {
		'generic-cblas'
	} $else {
		'pure-v'
	}
}

fn base_record(case_id string, shape string, reps int) bu.Record {
	mut r := bu.new_record(suite, case_id, 'vsl')
	r.set_str('device', 'cpu')
	r.set_str('backend', backend())
	r.set_str('dtype', 'f64')
	r.set_str('shape', shape)
	r.set_str('threads', '1 (VSL ml estimators are single-threaded)')
	r.set_num('warmups', f64(warmups))
	r.set_num('repetitions', f64(reps))
	return r
}

fn fail_record(case_id string, shape string, reason string) {
	mut r := base_record(case_id, shape, 0)
	r.set_str('status', 'fail')
	r.set_str('fail_reason', reason)
	r.emit()
}

fn time_reps(reps int, body fn ()) []f64 {
	for _ in 0 .. warmups {
		body()
	}
	mut samples := []f64{cap: reps}
	for _ in 0 .. reps {
		t0 := now_ms()
		body()
		samples << now_ms() - t0
	}
	return samples
}

fn main() {
	which := if os.args.len > 1 { os.args[1] } else { 'all' }
	if which in ['linreg', 'all'] {
		bench_linreg()
	}
	if which in ['logreg', 'all'] {
		bench_logreg()
	}
	if which in ['kmeans', 'all'] {
		bench_kmeans()
	}
	if which in ['pca', 'all'] {
		bench_pca()
	}
}

// ---------------------------------------------------------------- linear regression

fn bench_linreg() {
	n, d := 2000, 16
	case_id := 'linreg_fit_${n}x${d}'
	mut g := Rng{}
	mut x := [][]f64{len: n, init: []f64{len: d}}
	mut y := []f64{len: n}
	for i in 0 .. n {
		mut v := 1.25
		for j in 0 .. d {
			x[i][j] = g.uniform()
			v += x[i][j] * (f64(j % 5) - 2.0)
		}
		y[i] = v + 0.1 * g.uniform()
	}
	setup_t := now_ms()
	mut data := ml.Data.from_raw_xy_sep(x, y) or {
		fail_record(case_id, '${n}x${d}', 'data: ${err}')
		return
	}
	mut model := ml.LinReg.new(mut data, 'bench_linreg')
	setup_ms := now_ms() - setup_t
	model.train()
	bias := model.params.get_bias()
	theta := model.params.access_thetas().clone()
	mut sse := 0.0
	for i in 0 .. n {
		e := model.predict(x[i]) - y[i]
		sse += e * e
	}
	mse := sse / f64(n)
	if !(mse < 0.05) || bias.str() == 'nan' {
		fail_record(case_id, '${n}x${d}', 'fit did not converge (mse=${mse})')
		return
	}
	reps := 20
	body := fn [mut model] () {
		model.train()
	}
	samples := time_reps(reps, body)
	mut r := base_record(case_id, '${n}x${d}', reps)
	r.set_str('op', 'LinReg.train vs sklearn LinearRegression.fit')
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('setup_ms', setup_ms)
	r.set_num('metric_mse', mse)
	r.set_num('converged', 1.0)
	mut check := [bias]
	check << theta
	r.set_vec('check_coefficients', check)
	r.set_num('check_tol_abs', 1e-8)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}

// -------------------------------------------------------------- logistic regression

fn bench_logreg() {
	n, d := 2000, 8
	case_id := 'logreg_fit_${n}x${d}'
	mut g := Rng{}
	mut x := [][]f64{len: n, init: []f64{len: d}}
	mut y := []f64{len: n}
	for i in 0 .. n {
		mut z := -0.3
		for j in 0 .. d {
			x[i][j] = g.uniform()
			z += x[i][j] * (f64(j % 3) - 1.0) * 1.5
		}
		p := 1.0 / (1.0 + math.exp(-z))
		u := (g.uniform() + 1.0) / 2.0
		y[i] = if u < p { 1.0 } else { 0.0 }
	}
	setup_t := now_ms()
	mut data := ml.Data.from_raw_xy_sep(x, y) or {
		fail_record(case_id, '${n}x${d}', 'data: ${err}')
		return
	}
	mut model := ml.LogReg.new(mut data, 'bench_logreg')
	setup_ms := now_ms() - setup_t
	cfg := ml.LogRegTrainConfig{
		epochs:     100
		tolerance:  1e-12
		use_newton: true
	}
	reset := fn [mut model, d] () {
		model.params.set_thetas([]f64{len: d})
		model.params.set_bias(0.0)
	}
	reset()
	model.train(cfg)
	grad, grad_b := model.gradients()
	mut gnorm := grad_b * grad_b
	for v in grad {
		gnorm += v * v
	}
	gnorm = math.sqrt(gnorm)
	if !(gnorm < 1e-8) {
		fail_record(case_id, '${n}x${d}', 'newton did not converge (|grad|=${gnorm})')
		return
	}
	bias := model.params.get_bias()
	theta := model.params.access_thetas().clone()
	mut correct := 0
	mut logloss := 0.0
	for i in 0 .. n {
		p := model.predict(x[i])
		if (p >= 0.5) == (y[i] == 1.0) {
			correct++
		}
		logloss -= if y[i] == 1.0 { math.log(p) } else { math.log(1.0 - p) }
	}
	reps := 10
	body := fn [mut model, cfg, reset] () {
		reset()
		model.train(cfg)
	}
	samples := time_reps(reps, body)
	mut r := base_record(case_id, '${n}x${d}', reps)
	r.set_str('op', 'LogReg.train(newton, no penalty) vs sklearn LogisticRegression(newton-cholesky)')
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('setup_ms', setup_ms)
	r.set_num('metric_accuracy', f64(correct) / f64(n))
	r.set_num('metric_logloss', logloss / f64(n))
	r.set_num('grad_norm', gnorm)
	r.set_num('converged', 1.0)
	mut check := [bias]
	check << theta
	r.set_vec('check_coefficients', check)
	r.set_num('check_tol_abs', 1e-6)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}

// ------------------------------------------------------------------------- k-means

fn bench_kmeans() {
	n, d, k := 5000, 8, 5
	case_id := 'kmeans_fit_${n}x${d}_k${k}'
	mut g := Rng{}
	mut x := [][]f64{len: n, init: []f64{len: d}}
	for i in 0 .. n {
		b := i % k
		for j in 0 .. d {
			center := 8.0 * f64((b * 3 + j * 5) % 7) - 24.0
			x[i][j] = center + 0.5 * g.uniform()
		}
	}
	// All k initial centroids come from blob 0, so Lloyd needs several iterations.
	init := [][]f64{len: k, init: x[index * k].clone()}
	setup_t := now_ms()
	mut data := ml.Data.from_raw_x(x) or {
		fail_record(case_id, '${n}x${d}', 'data: ${err}')
		return
	}
	mut model := ml.Kmeans.new_checked(mut data, k, 'bench_kmeans') or {
		fail_record(case_id, '${n}x${d}', 'model: ${err}')
		return
	}
	setup_ms := now_ms() - setup_t
	epochs := 300
	fit := fn [mut model, init, epochs] () {
		model.set_centroids(init)
		model.train(ml.TrainConfig{
			epochs:          epochs
			tol_norm_change: 1e-12
		})
	}
	fit()
	model.find_closest_centroids()
	inertia := model.inertia()
	// Converged when one more Lloyd step leaves centroids unchanged.
	before := model.centroids.map(it.clone())
	model.find_closest_centroids()
	model.compute_centroids()
	mut shift := 0.0
	for c in 0 .. k {
		for j in 0 .. d {
			shift = math.max(shift, math.abs(model.centroids[c][j] - before[c][j]))
		}
	}
	if !(shift < 1e-9) {
		fail_record(case_id, '${n}x${d}', 'k-means did not reach a Lloyd fixed point (shift=${shift})')
		return
	}
	reps := 10
	samples := time_reps(reps, fit)
	mut r := base_record(case_id, '${n}x${d}', reps)
	r.set_str('op', 'Kmeans.train (Lloyd, fixed initial centroids) vs sklearn KMeans(init=array, n_init=1)')
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('setup_ms', setup_ms)
	r.set_num('metric_inertia', inertia)
	r.set_num('converged', 1.0)
	r.set_vec('check_inertia', [inertia])
	r.set_num('check_tol_rel', 1e-9)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}

// ------------------------------------------------------------------------------ PCA

fn bench_pca() {
	n, d, comps := 2000, 16, 3
	case_id := 'pca_fit_${n}x${d}_c${comps}'
	mut g := Rng{}
	scales := [3.0, 2.0, 1.0]
	mut x := [][]f64{len: n, init: []f64{len: d}}
	for i in 0 .. n {
		mut z := []f64{len: 3}
		for c in 0 .. 3 {
			z[c] = g.uniform() * scales[c]
		}
		for j in 0 .. d {
			mut v := 0.0
			for c in 0 .. 3 {
				v += z[c] * (f64((j * (c + 2) + c) % 7) - 3.0) / 3.0
			}
			x[i][j] = v + 0.1 * g.uniform()
		}
	}
	mut model := ml.PCA.new(comps) or {
		fail_record(case_id, '${n}x${d}', 'model: ${err}')
		return
	}
	model.fit(x) or {
		fail_record(case_id, '${n}x${d}', 'fit: ${err}')
		return
	}
	ev := model.explained_variance.clone()
	mut ratio_sum := 0.0
	for v in model.explained_variance_ratio {
		ratio_sum += v
	}
	mut abs_components := []f64{}
	for row in model.components {
		for v in row {
			abs_components << math.abs(v)
		}
	}
	if !(ev[0] > 0.0) || !(ratio_sum > 0.5 && ratio_sum <= 1.0 + 1e-9) {
		fail_record(case_id, '${n}x${d}', 'unexpected spectrum (ratio sum=${ratio_sum})')
		return
	}
	reps := 5
	body := fn [mut model, x] () {
		model.fit(x) or { panic(err) }
	}
	samples := time_reps(reps, body)
	mut r := base_record(case_id, '${n}x${d}', reps)
	r.set_str('op', 'PCA.fit (Jacobi on covariance) vs sklearn PCA(svd_solver=full)')
	r.set_stats(bu.summarize_samples(samples))
	r.set_num('metric_explained_variance_ratio_sum', ratio_sum)
	r.set_num('converged', 1.0)
	r.set_vec('check_explained_variance', ev)
	r.set_vec('check_abs_components', abs_components)
	r.set_num('check_tol_rel', 1e-7)
	r.set_num('check_tol_abs', 1e-6)
	r.set_num('peak_rss_kib', bu.peak_rss_kib())
	r.emit()
}
