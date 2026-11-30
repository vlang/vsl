module signal

import math

fn finite_wavelet_values(values []f64, name string) ! {
	for value in values {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('signal.${name}: inputs must be finite')
		}
	}
}

// haar_forward computes one level of the orthonormal discrete Haar transform.
// For odd-length input, the last sample is repeated before transforming, so the
// returned approximation and detail arrays have length ceil(n/2).
pub fn haar_forward(values []f64) !([]f64, []f64) {
	if values.len == 0 {
		return error('signal.haar_forward: input must not be empty')
	}
	finite_wavelet_values(values, 'haar_forward') or {
		return err
	}
	mut extended := values.clone()
	if values.len % 2 == 1 {
		extended << values[values.len - 1]
	}
	mut approximation := []f64{len: extended.len / 2}
	mut detail := []f64{len: extended.len / 2}
	factor := 1.0 / math.sqrt(2.0)
	for k in 0 .. approximation.len {
		left := extended[2 * k]
		right := extended[2 * k + 1]
		approximation[k] = left * factor + right * factor
		detail[k] = left * factor - right * factor
	}
	return approximation, detail
}

// haar_inverse reconstructs the signal from one Haar level. The result has
// length 2 * len(approximation); an odd original length was extended by
// repeating its last sample in haar_forward.
pub fn haar_inverse(approximation []f64, detail []f64) ![]f64 {
	if approximation.len == 0 || approximation.len != detail.len {
		return error('signal.haar_inverse: approximation and detail must have equal non-zero length')
	}
	finite_wavelet_values(approximation, 'haar_inverse') or {
		return err
	}
	finite_wavelet_values(detail, 'haar_inverse') or {
		return err
	}
	mut reconstructed := []f64{len: 2 * approximation.len}
	factor := 1.0 / math.sqrt(2.0)
	for k in 0 .. approximation.len {
		average := approximation[k]
		difference := detail[k]
		reconstructed[2 * k] = average * factor + difference * factor
		reconstructed[2 * k + 1] = average * factor - difference * factor
	}
	return reconstructed
}
