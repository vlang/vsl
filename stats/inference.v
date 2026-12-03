module stats

import math
import vsl.fun

// Alternative selects the alternative hypothesis of a test.
pub enum Alternative {
	two_sided
	less
	greater
}

// PAdjustMethod selects the multiple-comparison correction.
pub enum PAdjustMethod {
	bonferroni
	benjamini_hochberg
}

// TTestResult holds a t statistic, its p-value, degrees of freedom, the
// estimated standard error of the difference, and the observed difference.
pub struct TTestResult {
pub:
	statistic      f64
	p_value        f64
	df             f64
	standard_error f64
	difference     f64
}

// ChiSquareResult holds a chi-square statistic, its p-value, and degrees of
// freedom.
pub struct ChiSquareResult {
pub:
	statistic f64
	p_value   f64
	df        f64
}

// ConfidenceInterval holds a two-sided estimate and its bounds.
// For t-based intervals the bounds use the Student t distribution with `df`
// degrees of freedom. For Wilson score intervals (e.g. proportion intervals)
// the bounds use normal scores and `df` does not affect the result.
pub struct ConfidenceInterval {
pub:
	estimate   f64
	lower      f64
	upper      f64
	confidence f64
	df         f64
}

const beta_fpmin = 1e-300
const beta_eps = 3e-14
const beta_max_iter = 300
const gamma_cf_max_iter = 10000

fn beta_continued_fraction(a f64, b f64, x f64) f64 {
	mut qab := a + b
	mut qap := a + 1.0
	mut qam := a - 1.0
	mut c := 1.0
	mut d := 1.0 - qab * x / qap
	if math.abs(d) < beta_fpmin {
		d = beta_fpmin
	}
	d = 1.0 / d
	mut h := d
	for m := 1; m <= beta_max_iter; m++ {
		m2 := 2 * m
		mf := f64(m)
		mut aa := mf * (b - mf) * x / ((qam + m2) * (a + m2))
		d = 1.0 + aa * d
		if math.abs(d) < beta_fpmin {
			d = beta_fpmin
		}
		c = 1.0 + aa / c
		if math.abs(c) < beta_fpmin {
			c = beta_fpmin
		}
		d = 1.0 / d
		h *= d * c
		aa = -(a + mf) * (qab + mf) * x / ((a + m2) * (qap + m2))
		d = 1.0 + aa * d
		if math.abs(d) < beta_fpmin {
			d = beta_fpmin
		}
		c = 1.0 + aa / c
		if math.abs(c) < beta_fpmin {
			c = beta_fpmin
		}
		d = 1.0 / d
		del := d * c
		h *= del
		if math.abs(del - 1.0) < beta_eps {
			break
		}
	}
	return h
}

fn beta_regularized(a f64, b f64, x f64) f64 {
	if x <= 0.0 {
		return 0.0
	}
	if x >= 1.0 {
		return 1.0
	}
	log_front := fun.log_gamma(a + b) - fun.log_gamma(a) - fun.log_gamma(b) +
		a * math.log(x) + b * math.log(1.0 - x)
	front := math.exp(log_front)
	if x < (a + 1.0) / (a + b + 2.0) {
		return front * beta_continued_fraction(a, b, x) / a
	}
	return 1.0 - front * beta_continued_fraction(b, a, 1.0 - x) / b
}

// t_upper_tail_log evaluates P(T > t) from log_abs_t = log|t| using the
// leading small-x term of I_x(a, 1/2) in the log domain. It covers huge |t|
// whose square overflows, where the tail is vanishing but representable.
fn t_upper_tail_log(log_abs_t f64, df f64) f64 {
	if df <= 0.0 {
		return math.nan()
	}
	a := df * 0.5
	log_x := math.log(df) - 2.0 * log_abs_t
	log_front := fun.log_gamma(a + 0.5) - fun.log_gamma(a) - fun.log_gamma(0.5) + a * log_x
	return 0.5 * math.exp(log_front - math.log(a))
}

// t_upper_tail returns P(T > t) for a Student t with df degrees of freedom.
fn t_upper_tail(t f64, df f64) f64 {
	if df <= 0.0 {
		return math.nan()
	}
	abs_t := math.abs(t)
	if !finite_value(abs_t) {
		return 0.0
	}
	if abs_t <= math.sqrt(df) {
		// For small |t| the ratio df / (df + t*t) rounds to one, which would
		// report a tail of exactly one half. Evaluate the complement
		// 0.5 - 0.5 * P(B <= t*t / (df + t*t)) instead; the complementary
		// argument stays representable near zero.
		y := abs_t * abs_t / (df + abs_t * abs_t)
		return 0.5 - 0.5 * beta_regularized(0.5, df * 0.5, y)
	}
	x := df / (df + abs_t * abs_t)
	if x == 0.0 {
		// t*t overflowed: the continued fraction approaches one, so the
		// leading log-domain term above is the whole tail.
		return t_upper_tail_log(math.log(abs_t), df)
	}
	return 0.5 * beta_regularized(df * 0.5, 0.5, x)
}

fn t_critical(alpha f64, df f64) !f64 {
	mut low := 0.0
	mut high := 1.0
	for t_upper_tail(high, df) > alpha {
		if high >= 1e300 {
			return error('stats.mean_confidence_interval: confidence is too close to one')
		}
		high *= 2.0
	}
	for _ in 0 .. 200 {
		mid := 0.5 * (low + high)
		if t_upper_tail(mid, df) > alpha {
			low = mid
		} else {
			high = mid
		}
	}
	return 0.5 * (low + high)
}

// t_central_probability returns P(|T| <= t) for a Student t with df degrees
// of freedom. It evaluates the complementary beta argument directly so tiny
// probabilities do not round away in the 1.0 - confidence subtraction.
fn t_central_probability(t f64, df f64) f64 {
	if df <= 0.0 {
		return math.nan()
	}
	abs_t := math.abs(t)
	if !finite_value(abs_t) {
		return 1.0
	}
	y := abs_t * abs_t / (df + abs_t * abs_t)
	if !finite_value(y) {
		return 1.0
	}
	return beta_regularized(0.5, df * 0.5, y)
}

fn t_critical_central(confidence f64, df f64) !f64 {
	mut low := 0.0
	mut high := 1.0
	for t_central_probability(high, df) < confidence {
		if high >= 1e300 {
			return error('stats.mean_confidence_interval: cannot bracket the critical value')
		}
		high *= 2.0
	}
	for _ in 0 .. 200 {
		mid := 0.5 * (low + high)
		if t_central_probability(mid, df) < confidence {
			low = mid
		} else {
			high = mid
		}
	}
	return 0.5 * (low + high)
}

fn gamma_series(a f64, x f64) !f64 {
	mut sum := 1.0 / a
	mut term := sum
	for n := 1; n <= 500; n++ {
		term *= x / (a + f64(n))
		sum += term
		if math.abs(term) < math.abs(sum) * 1e-15 {
			return sum * math.exp(-x + a * math.log(x) - fun.log_gamma(a))
		}
	}
	return error('stats: gamma series did not converge')
}

fn gamma_continued_fraction(a f64, x f64) !f64 {
	mut b := x + 1.0 - a
	mut c := 1.0 / beta_fpmin
	mut d := 1.0 / b
	mut h := d
	for i := 1; i <= gamma_cf_max_iter; i++ {
		an := -f64(i) * (f64(i) - a)
		b += 2.0
		d = an * d + b
		if math.abs(d) < beta_fpmin {
			d = beta_fpmin
		}
		c = b + an / c
		if math.abs(c) < beta_fpmin {
			c = beta_fpmin
		}
		d = 1.0 / d
		del := d * c
		h *= del
		if math.abs(del - 1.0) < 1e-15 {
			return h
		}
	}
	return error('stats: gamma continued fraction did not converge')
}

// gamma_upper_continued returns Q(a, x) through the continued fraction.
fn gamma_upper_continued(a f64, x f64) !f64 {
	return math.exp(-x + a * math.log(x) - fun.log_gamma(a)) * gamma_continued_fraction(a, x)!
}

// gamma_upper_regularized returns Q(a, x), the upper regularized gamma.
fn gamma_upper_regularized(a f64, x f64) !f64 {
	if x <= 0.0 {
		return 1.0
	}
	if x < a + 1.0 {
		lower := gamma_series(a, x) or {
			series_err := err
			// The series needs far more than its iteration cap for large
			// shapes with x near a; the continued fraction converges there.
			return gamma_upper_continued(a, x) or { return series_err }
		}
		return 1.0 - lower
	}
	return gamma_upper_continued(a, x)
}

fn chi_square_upper_tail(x f64, df f64) !f64 {
	if df <= 0.0 || x < 0.0 {
		return math.nan()
	}
	if x == 0.0 {
		return 1.0
	}
	return gamma_upper_regularized(df * 0.5, x * 0.5)
}

fn finite_value(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

fn clamp_probability(p f64) f64 {
	if p < 0.0 {
		return 0.0
	}
	if p > 1.0 {
		return 1.0
	}
	return p
}

fn inference_sample(values []f64, name string) !Summary {
	if values.len < 2 {
		return error('${name}: sample must contain at least two observations')
	}
	summary := summarize(values, 1) or {
		return err
	}
	if summary.variance <= 0.0 || !finite_value(summary.variance) {
		return error('${name}: sample variance must be positive and finite')
	}
	return summary
}

fn t_p_value(statistic f64, df f64, alternative Alternative) f64 {
	return t_p_value_tail(statistic, clamp_probability(t_upper_tail(math.abs(statistic),
		df)), alternative)
}

// t_p_value_from_log_tail combines a precomputed upper tail with the
// sidedness. It covers statistics whose magnitude overflowed f64: the tail
// itself is evaluated from log|t| = log|difference| - log(standard_error)
// before the overflowing division.
fn t_p_value_from_log_tail(statistic f64, log_ratio f64, df f64, alternative Alternative) f64 {
	return t_p_value_tail(statistic, clamp_probability(t_upper_tail_log(log_ratio,
		df)), alternative)
}

fn t_p_value_tail(statistic f64, tail f64, alternative Alternative) f64 {
	result := match alternative {
		.two_sided { 2.0 * tail }
		.greater {
			if statistic >= 0.0 {
				tail
			} else {
				1.0 - tail
			}
		}
		.less {
			if statistic <= 0.0 {
				tail
			} else {
				1.0 - tail
			}
		}
	}
	return clamp_probability(result)
}

// mean_confidence_interval returns a two-sided t confidence interval for the
// population mean. confidence must lie strictly between 0 and 1.
pub fn mean_confidence_interval(sample []f64, confidence f64) !ConfidenceInterval {
	if !finite_value(confidence) || confidence <= 0.0 || confidence >= 1.0 {
		return error('stats.mean_confidence_interval: confidence must be between 0 and 1')
	}
	summary := inference_sample(sample, 'stats.mean_confidence_interval')!
	df := f64(summary.count - 1)
	// Small confidence values round away in 0.5 * (1.0 - confidence), so
	// solve for the probability between -t and t directly; near one the
	// upper-tail target keeps full precision instead.
	critical := if confidence <= 0.5 {
		t_critical_central(confidence, df)!
	} else {
		t_critical(0.5 * (1.0 - confidence), df)!
	}
	standard_error := summary.stddev / math.sqrt(f64(summary.count))
	return ConfidenceInterval{
		estimate:   summary.mean
		lower:      summary.mean - critical * standard_error
		upper:      summary.mean + critical * standard_error
		confidence: confidence
		df:         df
	}
}

// t_test_one_sample tests whether the sample mean differs from mu.
pub fn t_test_one_sample(sample []f64, mu f64, alternative Alternative) !TTestResult {
	if !finite_value(mu) {
		return error('stats.t_test_one_sample: mu must be finite')
	}
	summary := inference_sample(sample, 'stats.t_test_one_sample')!
	standard_error := summary.stddev / math.sqrt(f64(summary.count))
	difference := summary.mean - mu
	statistic := difference / standard_error
	df := f64(summary.count - 1)
	p_value := if finite_value(statistic) {
		t_p_value(statistic, df, alternative)
	} else {
		// difference / standard_error overflowed: the tail is vanishing but
		// representable, so evaluate it from the log-ratio. Both parts are
		// finite here because the sample moments and mu are finite.
		log_ratio := math.log(math.abs(difference)) - math.log(standard_error)
		t_p_value_from_log_tail(statistic, log_ratio, df, alternative)
	}
	return TTestResult{
		statistic:      statistic
		p_value:        p_value
		df:             df
		standard_error: standard_error
		difference:     difference
	}
}

// t_test_paired tests the mean of after - before against zero. The slices must
// have equal lengths and contain at least two finite pairs.
pub fn t_test_paired(before []f64, after []f64, alternative Alternative) !TTestResult {
	if before.len != after.len {
		return error('stats.t_test_paired: samples must have the same length')
	}
	mut differences := []f64{cap: before.len}
	for i, value in before {
		if !finite_value(value) || !finite_value(after[i]) {
			return error('stats.t_test_paired: samples must be finite')
		}
		differences << after[i] - value
	}
	return t_test_one_sample(differences, 0.0, alternative)
}

// t_test_independent compares two independent samples. With equal_var true it
// uses the pooled-variance Student test; otherwise it uses Welch's test.
pub fn t_test_independent(a []f64, b []f64, equal_var bool, alternative Alternative) !TTestResult {
	left := inference_sample(a, 'stats.t_test_independent')!
	right := inference_sample(b, 'stats.t_test_independent')!
	na := f64(left.count)
	nb := f64(right.count)
	va_over_na := left.variance / na
	vb_over_nb := right.variance / nb
	mut standard_error := 0.0
	mut df := 0.0
	if equal_var {
		denom := na + nb - 2.0
		weight_a := (na - 1.0) / denom
		pooled := weight_a * left.variance + (1.0 - weight_a) * right.variance
		standard_error = math.sqrt(pooled * (1.0 / na + 1.0 / nb))
		df = denom
	} else {
		standard_error = math.sqrt(va_over_na + vb_over_nb)
		scale := math.max(va_over_na, vb_over_nb)
		if scale <= 0.0 {
			return error('stats.t_test_independent: Welch degrees of freedom are undefined')
		}
		a_scaled := va_over_na / scale
		b_scaled := vb_over_nb / scale
		denominator := (a_scaled * a_scaled) / (na - 1.0) +
			(b_scaled * b_scaled) / (nb - 1.0)
		if denominator <= 0.0 {
			return error('stats.t_test_independent: Welch degrees of freedom are undefined')
		}
		df = (a_scaled + b_scaled) * (a_scaled + b_scaled) / denominator
	}
	if !finite_value(standard_error) || standard_error <= 0.0 || !finite_value(df) || df <= 0.0 {
		return error('stats.t_test_independent: test statistics are not finite')
	}
	difference := left.mean - right.mean
	statistic := difference / standard_error
	p_value := if finite_value(statistic) {
		t_p_value(statistic, df, alternative)
	} else {
		// See t_test_one_sample: evaluate the vanishing tail from the
		// log-ratio before the overflowing division.
		log_ratio := math.log(math.abs(difference)) - math.log(standard_error)
		t_p_value_from_log_tail(statistic, log_ratio, df, alternative)
	}
	return TTestResult{
		statistic:      statistic
		p_value:        p_value
		df:             df
		standard_error: standard_error
		difference:     difference
	}
}

// chi_square_goodness_of_fit compares observed counts with expected counts.
// Expected counts must be positive; degrees of freedom are len(observed) - 1.
pub fn chi_square_goodness_of_fit(observed []f64, expected []f64) !ChiSquareResult {
	if observed.len != expected.len || observed.len < 2 {
		return error('stats.chi_square_goodness_of_fit: samples must have equal length of at least two')
	}
	mut statistic := 0.0
	mut observed_total := 0.0
	mut expected_total := 0.0
	for i, count in observed {
		target := expected[i]
		if !finite_value(count) || !finite_value(target) || count < 0.0 || target <= 0.0 {
			return error('stats.chi_square_goodness_of_fit: counts must be finite and non-negative, expected counts positive')
		}
		observed_total += count
		expected_total += target
		delta := count - target
		statistic += chi_square_term(delta, target)
	}
	if !finite_value(statistic) {
		return error('stats.chi_square_goodness_of_fit: statistic overflowed f64')
	}
	if observed_total <= 0.0 || !finite_value(observed_total) || !finite_value(expected_total) {
		return error('stats.chi_square_goodness_of_fit: observed total must be positive and finite')
	}
	// Compare the totals relatively: an absolute floor accepts expected counts
	// with a wildly wrong total whenever both totals are tiny.
	tolerance := 1e-12 * math.max(math.abs(observed_total), math.abs(expected_total))
	if math.abs(observed_total - expected_total) > tolerance {
		return error('stats.chi_square_goodness_of_fit: observed and expected totals must agree')
	}
	df := f64(observed.len - 1)
	return ChiSquareResult{
		statistic: statistic
		p_value:   clamp_probability(chi_square_upper_tail(statistic, df)!)
		df:        df
	}
}

// chi_square_term returns the (delta*delta)/expected contribution arranged so
// a representable result cannot overflow on the way there: delta/sqrt(expected)
// is at most sqrt(contribution), so squaring it stays within f64 range whenever
// the contribution itself does.
fn chi_square_term(delta f64, expected f64) f64 {
	scaled := delta / math.sqrt(expected)
	return scaled * scaled
}

// chi_square_independence tests rows against columns of a contingency table.
// Every expected count must be positive.
pub fn chi_square_independence(table [][]f64) !ChiSquareResult {
	rows := table.len
	if rows < 2 || table[0].len < 2 {
		return error('stats.chi_square_independence: table must be at least 2x2')
	}
	cols := table[0].len
	mut row_sums := []f64{len: rows}
	mut col_sums := []f64{len: cols}
	mut total := 0.0
	for i, row in table {
		if row.len != cols {
			return error('stats.chi_square_independence: rows must have equal length')
		}
		for j, count in row {
			if !finite_value(count) || count < 0.0 {
				return error('stats.chi_square_independence: counts must be finite and non-negative')
			}
			row_sums[i] += count
			col_sums[j] += count
			total += count
		}
	}
	if !finite_value(total) || total <= 0.0 {
		return error('stats.chi_square_independence: total count must be positive and finite')
	}
	mut statistic := 0.0
	for i, row in table {
		for j, count in row {
			// Divide the larger margin by the total before multiplying by the
			// smaller margin: the intermediate ratio stays at or below one, so
			// a representable expected count cannot round to zero on the way.
			mut expected := 0.0
			if row_sums[i] >= col_sums[j] {
				expected = (row_sums[i] / total) * col_sums[j]
			} else {
				expected = (col_sums[j] / total) * row_sums[i]
			}
			if expected <= 0.0 {
				return error('stats.chi_square_independence: expected counts must be positive')
			}
			delta := count - expected
			statistic += chi_square_term(delta, expected)
		}
	}
	if !finite_value(statistic) {
		return error('stats.chi_square_independence: statistic overflowed f64')
	}
	df := f64((rows - 1) * (cols - 1))
	return ChiSquareResult{
		statistic: statistic
		p_value:   clamp_probability(chi_square_upper_tail(statistic, df)!)
		df:        df
	}
}

struct IndexedP {
	value f64
	index int
}

fn compare_indexed_p(a &IndexedP, b &IndexedP) int {
	if a.value < b.value {
		return -1
	}
	if a.value > b.value {
		return 1
	}
	return 0
}

// adjust_p_values corrects a slice of p-values for multiple comparisons.
// Bonferroni multiplies by the number of tests; Benjamini-Hochberg uses the
// step-up procedure and preserves monotonicity after capping at one.
pub fn adjust_p_values(pvalues []f64, method PAdjustMethod) ![]f64 {
	if pvalues.len == 0 {
		return error('stats.adjust_p_values: p-values must not be empty')
	}
	for p in pvalues {
		if !finite_value(p) || p < 0.0 || p > 1.0 {
			return error('stats.adjust_p_values: p-values must be finite and between 0 and 1')
		}
	}
	m := f64(pvalues.len)
	if method == .bonferroni {
		mut adjusted := []f64{len: pvalues.len}
		for i, p in pvalues {
			adjusted[i] = clamp_probability(p * m)
		}
		return adjusted
	}
	mut items := []IndexedP{cap: pvalues.len}
	for i, p in pvalues {
		items << IndexedP{p, i}
	}
	items.sort_with_compare(compare_indexed_p)
	mut adjusted := []f64{len: pvalues.len}
	mut running := 1.0
	for i := pvalues.len - 1; i >= 0; i-- {
		candidate := m / f64(i + 1) * items[i].value
		if candidate < running {
			running = candidate
		}
		adjusted[items[i].index] = clamp_probability(running)
	}
	return adjusted
}
