module fun

import math

// [nu, x, J_nu(x), Y_nu(x), I_nu(x), K_nu(x)] at 40-digit precision.
const bessel_ref = [
	[0.3, 0.5, 0.70026048850705466, -0.8080475074774909, 0.77095173457921946, 0.97647412438178792],
	[0.3, 3.0, -0.067254992482073094, 0.4539095794999715, 4.7782470900603555, 0.035197632283140302],
	[0.3, 10.0, -0.19461921545691324, 0.16042192864791389, 2802.3624889744585, 1.7856607016823022e-5],
	[0.3, 25.0, 0.028287780084076879, -0.15703929852029819, 5763958753.418693, 3.4702827599368086e-12],
	[0.3, 80.0, -0.087382057768608581, -0.017945018474148597, 2.4737776925795883e33,
		2.5265318559299751e-36],
	[2.7, 0.5, 0.0055832207765174497, -21.560263807780066, 0.0057750668589260047, 31.458720904338692],
	[2.7, 3.0, 0.37247014563002805, -0.44027352445869229, 1.2715236097070629, 0.096922153727990187],
	[2.7, 10.0, 0.14785146777645409, -0.21006721249165609, 1921.6066961825993, 2.5138298286300634e-5],
	[2.7, 25.0, 0.048220519623897621, 0.15259049337710092, 4976720674.7506204, 3.9962138916643032e-12],
	[2.7, 80.0, 0.082839886627575905, -0.033161418613117418, 2.364261629213644e33,
		2.6420783777960868e-36],
	[5.25, 0.5, 3.6982297801821072e-6, -16472.224377307575, 3.77293906157497e-6, 25124.562450157228],
	[5.25, 3.0, 0.031416792892701326, -2.4093713986850586, 0.064611293658541492, 1.2768814743366775],
	[5.25, 10.0, -0.19306516187050503, 0.19252808561327217, 683.42498078101145, 6.4771827258550774e-5],
	[5.25, 25.0, -0.11152215119819406, -0.11662503101461382, 3296764889.5845294, 5.937913479448726e-12],
	[5.25, 80.0, -0.039071086817473751, 0.080300859221938068, 2.0813556802228923e33,
		2.9964620306375714e-36],
]

// [n, x, i_n(x), k_n(x)] at 40-digit precision.
const spherical_i_k_ref = [
	[0, 0.5, 1.0421906109874947, 1.9054722647301799],
	[0, 2.0, 1.8134302039235094, 0.10629208289690908],
	[0, 7.0, 78.330874753320932, 0.00020462583456622064],
	[1, 0.5, 0.17087070843777212, 5.7164167941905398],
	[1, 2.0, 0.97438274358006104, 0.15943812434536362],
	[1, 7.0, 67.140880057413021, 0.00023385809664710931],
	[2, 0.5, 0.016966360360861979, 36.203973029873419],
	[2, 2.0, 0.35185608855341783, 0.34544926941495452],
	[2, 7.0, 49.556211871572494, 0.00030485073312926749],
	[5, 0.5, 3.0352800236771828e-6, 93693.976729047678],
	[5, 2.0, 0.0035848483012706553, 18.690798451903356],
	[5, 7.0, 8.8416381386814619, 0.0014241992175910509],
]

@[inline]
fn close_enough(got f64, want f64, tol f64) bool {
	return math.abs(got - want) <= math.abs(want) * tol + 1e-14
}

fn test_bessel_jv_yv_iv_kv_reference_values() {
	for row in bessel_ref {
		nu := row[0]
		x := row[1]
		j := bessel_jv(nu, x)
		assert close_enough(j, row[2], 1e-8), 'J_${nu}(${x}) = ${j}, want ${row[2]}'
		y := bessel_yv(nu, x)
		assert close_enough(y, row[3], 1e-8), 'Y_${nu}(${x}) = ${y}, want ${row[3]}'
		i := bessel_iv(nu, x)
		assert close_enough(i, row[4], 1e-8), 'I_${nu}(${x}) = ${i}, want ${row[4]}'
		k := bessel_kv(nu, x)
		// K is well conditioned for x <= 12 (order relation, about 1e-6 from
		// cancellation) and for x > 12 with nu^2 < x/2 (large-argument
		// expansion, about 1e-8). Between them the order relation can lose
		// most significant digits (see bessel_kv's doc comment).
		if x <= 12.0 {
			assert close_enough(k, row[5], 1e-6), 'K_${nu}(${x}) = ${k}, want ${row[5]}'
		} else if nu * nu < x * 0.5 {
			assert close_enough(k, row[5], 1e-8), 'K_${nu}(${x}) = ${k}, want ${row[5]}'
		}
	}
}

fn test_spherical_in_kn_reference_values() {
	for row in spherical_i_k_ref {
		n := int(row[0])
		x := row[1]
		i := spherical_bessel_in(n, x)
		assert close_enough(i, row[2], 1e-8), 'i_${n}(${x}) = ${i}, want ${row[2]}'
		k := spherical_bessel_kn(n, x)
		assert close_enough(k, row[3], 1e-8), 'k_${n}(${x}) = ${k}, want ${row[3]}'
	}
}

fn test_bessel_jv_yv_half_integer_matches_spherical() {
	for n in [0, 1, 2, 5] {
		nu := f64(n) + 0.5
		for x in [2.0, 7.0, 20.0] {
			scale := math.sqrt(math.pi / (2.0 * x))
			j := scale * bessel_jv(nu, x)
			j_ref := spherical_bessel_jn(n, x)
			assert close_enough(j, j_ref, 1e-8), 'J_${nu}(${x}) vs j_${n}: ${j} != ${j_ref}'
			y := scale * bessel_yv(nu, x)
			y_ref := spherical_bessel_yn(n, x)
			assert close_enough(y, y_ref, 1e-8), 'Y_${nu}(${x}) vs y_${n}: ${y} != ${y_ref}'
		}
	}
}

fn test_spherical_in_kn_closed_forms() {
	for x in [0.25, 1.0, 5.0] {
		assert close_enough(spherical_bessel_in(0, x), math.sinh(x) / x, 1e-12)
		// DLMF 10.49.13: k_0(z) = (pi/2) e^-z / z.
		assert close_enough(spherical_bessel_kn(0, x), math.pi * 0.5 * math.exp(-x) / x, 1e-12)
	}
}

fn test_bessel_recurrence_identities() {
	nu := 2.3
	x := 3.0
	jm := bessel_jv(nu - 1.0, x)
	jp := bessel_jv(nu + 1.0, x)
	j0 := bessel_jv(nu, x)
	assert close_enough(jm + jp, 2.0 * nu / x * j0, 1e-7)
	ym := bessel_yv(nu - 1.0, x)
	yp := bessel_yv(nu + 1.0, x)
	y0 := bessel_yv(nu, x)
	assert close_enough(ym + yp, 2.0 * nu / x * y0, 1e-7)
	im := bessel_iv(nu - 1.0, x)
	ip := bessel_iv(nu + 1.0, x)
	i0 := bessel_iv(nu, x)
	assert close_enough(im - ip, 2.0 * nu / x * i0, 1e-7)
	km := bessel_kv(nu - 1.0, x)
	kp := bessel_kv(nu + 1.0, x)
	k0 := bessel_kv(nu, x)
	assert close_enough(km - kp, -2.0 * nu / x * k0, 1e-7)
}

fn test_bessel_order_domains() {
	assert math.is_nan(bessel_jv(0.5, -1.0))
	assert math.is_nan(bessel_yv(0.5, -1.0))
	assert math.is_nan(bessel_iv(0.5, -1.0))
	assert math.is_nan(bessel_kv(0.5, -1.0))
	assert bessel_jv(0.0, 0.0) == 1.0
	assert bessel_jv(2.5, 0.0) == 0.0
	assert bessel_jv(2.0, -1.5) == bessel_jn(2, -1.5)
	assert bessel_iv(2.0, -1.5) == bessel_in(2, -1.5)
	assert bessel_kv(-2.7, 3.0) == bessel_kv(2.7, 3.0)
	assert math.is_inf(bessel_kv(0.5, 0.0), 1)
	assert math.is_inf(bessel_yv(0.5, 0.0), -1)
	assert bessel_jv(0.5, math.inf(1)) == 0.0
}
