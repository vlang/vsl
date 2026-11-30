module compute

import os
import math
import vsl.cuda

const f64_tol = 1e-10

fn test_gemm_cuda_matches_cpu_reference() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	if isnil(dev.cublas) {
		return
	}
	m := 2
	n := 2
	k := 3
	a := [f64(1), 2, 3, 4, 5, 6]
	b := [f64(7), 8, 9, 10, 11, 12]
	cpu := cpu_gemm_row_major(a, b, m, n, k)
	gpu := gemm_cuda(dev, a, b, m, n, k)!
	assert gpu.len == cpu.len
	for i in 0 .. gpu.len {
		assert math.abs(gpu[i] - cpu[i]) < f64_tol, 'gemm mismatch at ${i}'
	}
}

fn test_gemm_i8_i64_cuda_matches_cpu_reference() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	a := [i8(-128), 3, 5, 2, -7, 11]
	b := [i8(7), -8, -10, 11, 12, 5]
	cpu := cpu_gemm_i8_i64(a, b, 2, 2, 3)
	gpu := gemm_i8_i64_cuda(dev, a, b, 2, 2, 3)!
	assert gpu == cpu, 'INT8 GEMM mismatch: got ${gpu}, want ${cpu}'
}

fn test_gemm_i8_i64_cuda_reuses_preuploaded_b() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	a := [i8(-128), 3, 5, 2, -7, 11]
	b := [i8(7), -8, -10, 11, 12, 5]
	mut device_b := upload_i8_matrix_cuda(dev, b, 3, 2)!
	defer {
		device_b.release() or { panic(err) }
	}
	expected := cpu_gemm_i8_i64(a, b, 2, 2, 3)
	for _ in 0 .. 2 {
		got := gemm_i8_i64_cuda_with_b(dev, a, 2, 2, 3, device_b)!
		assert got == expected, 'preuploaded INT8 GEMM mismatch: got ${got}, want ${expected}'
	}
	if _ := gemm_i8_i64_cuda_with_b(dev, a, 2, 3, 3, device_b) {
		assert false, 'expected mismatched device matrix shape to fail'
	}
	other_device := &cuda.CudaDevice{
		device_id: dev.device_id + 1
	}
	if _ := gemm_i8_i64_cuda_with_b(other_device, a, 2, 2, 3, device_b) {
		assert false, 'expected mismatched CUDA device to fail'
	}
	device_b.release()!
	device_b.release()!
	if _ := gemm_i8_i64_cuda_with_b(dev, a, 2, 2, 3, device_b) {
		assert false, 'expected use after release to fail'
	}
}

fn test_gemm_i8_i64_cuda_splits_reductions_without_overflow() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	k := 131072
	a := []i8{len: 4 * k, init: -128}
	b := []i8{len: 4 * k, init: -128}
	got := gemm_i8_i64_cuda(dev, a, b, 4, 4, k)!
	for value in got {
		assert value == i64(k) * 16384
	}
}

fn test_gemm_i8_i64_cuda_handles_empty_shapes_without_device_access() ! {
	dev := &cuda.CudaDevice{}
	assert gemm_i8_i64_cuda(dev, [], [], 2, 3, 0)! == []i64{len: 6}
	assert gemm_i8_i64_cuda(dev, [], []i8{len: 12}, 0, 3, 4)! == []i64{}
	if _ := upload_i8_matrix_cuda(dev, [], 2, 2) {
		assert false, 'expected mismatched uploaded matrix length to fail before device access'
	}
	if _ := gemm_i8_i64_cuda(dev, [], [], -1, 1, 1) {
		assert false, 'expected negative dimensions to fail'
	}
	if _ := gemm_i8_i64_cuda(dev, [i8(1)], [], 1, 1, 2) {
		assert false, 'expected mismatched input length to fail'
	}
}

fn test_relu_cuda_matches_cpu_reference() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	if isnil(dev.cudnn) {
		return
	}
	x := [f64(-1), 2, -3, 4]
	cpu := relu_cpu_f64(x)
	gpu := relu_cuda(dev, x)!
	for i in 0 .. cpu.len {
		assert math.abs(gpu[i] - cpu[i]) < f64_tol
	}
}

fn test_mul_vec_cuda_matches_cpu_reference() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	if isnil(dev.cublas) {
		return
	}
	a := [f64(1), 2, 3, 4]
	b := [f64(5), 6, 7, 8]
	cpu := mul_vec_cpu_f64(a, b)
	gpu := mul_vec_cuda(dev, a, b)!
	for i in 0 .. cpu.len {
		assert math.abs(gpu[i] - cpu[i]) < f64_tol
	}
}

fn test_layernorm_cuda_matches_cpu_reference() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	assert layernorm_cuda_gpu_available(dev)
	assert new_cuda_backend_with_device(dev).supports('layernorm')
	x := [1.0, 2.0, 3.0, 4.0]
	gamma := [1.0, 1.0, 1.0, 1.0]
	beta := [0.0, 0.0, 0.0, 0.0]
	cpu := layernorm_cpu_f64(x, gamma, beta)!
	gpu := layernorm_cuda(dev, x, gamma, beta)!
	for i in 0 .. cpu.len {
		assert math.abs(gpu[i] - cpu[i]) < 1e-5, 'layernorm mismatch at ${i}'
	}
}

fn test_layernorm_cuda_reports_and_uses_cpu_fallback_without_gpu_kernel() ! {
	dev := &cuda.CudaDevice{}
	assert !layernorm_cuda_gpu_available(dev)
	backend := new_cuda_backend_with_device(dev)
	assert !backend.supports('layernorm')

	x := [1.0, 2.0, 3.0, 4.0]
	gamma := [1.0, 0.5, 2.0, -1.0]
	beta := [0.0, 1.0, -1.0, 2.0]
	assert layernorm_cuda(dev, x, gamma, beta)! == layernorm_cpu_f64(x, gamma, beta)!
}

fn test_layernorm_cuda_rejects_invalid_shapes_before_fallback() {
	dev := &cuda.CudaDevice{}
	if _ := layernorm_cuda(dev, [], [], []) {
		assert false, 'expected empty input to fail'
	}
	if _ := layernorm_cuda(dev, [1.0, 2.0], [1.0], [0.0, 0.0]) {
		assert false, 'expected affine parameter mismatch to fail'
	}
}

fn test_conv2d_cuda_matches_cpu_same_pad() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	if isnil(dev.cudnn) {
		return
	}
	input := [f64(1), 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
	kernel := [f64(1), 0, 0, 0, 0, 1, 0, 0, 0]
	gpu := conv2d_cuda(dev, input, kernel, 1, 4, 4, 1, 1, 3, 3, 1, 1) or { return }
	cpu := conv2d_cpu_same_pad_f64(input, kernel, 1, 4, 4, 1, 1, 3, 3, 1, 1)!
	for i in 0 .. gpu.len {
		assert math.abs(gpu[i] - cpu[i]) < 1e-5, 'conv2d mismatch at ${i}'
	}
}

fn cpu_gemm_row_major(a []f64, b []f64, m int, n int, k int) []f64 {
	mut c := []f64{len: m * n}
	for i in 0 .. m {
		for j in 0 .. n {
			mut sum := 0.0
			for p in 0 .. k {
				sum += a[i * k + p] * b[p * n + j]
			}
			c[i * n + j] = sum
		}
	}
	return c
}

fn cpu_gemm_i8_i64(a []i8, b []i8, m int, n int, k int) []i64 {
	mut c := []i64{len: m * n}
	for row in 0 .. m {
		for col in 0 .. n {
			mut sum := i64(0)
			for inner in 0 .. k {
				sum += i64(a[row * k + inner]) * i64(b[inner * n + col])
			}
			c[row * n + col] = sum
		}
	}
	return c
}

fn conv2d_cpu_same_pad_f64(input []f64, kernel []f64, batch int, in_h int, in_w int, in_ch int, out_ch int, k_h int, k_w int, stride_h int, stride_w int) ![]f64 {
	pad_h := (k_h - 1) / 2
	pad_w := (k_w - 1) / 2
	out_h := (in_h + 2 * pad_h - k_h) / stride_h + 1
	out_w := (in_w + 2 * pad_w - k_w) / stride_w + 1
	out_size := batch * out_ch * out_h * out_w
	mut out := []f64{len: out_size}
	for b in 0 .. batch {
		for oc in 0 .. out_ch {
			for oh in 0 .. out_h {
				for ow in 0 .. out_w {
					mut sum := 0.0
					for ic in 0 .. in_ch {
						for krow in 0 .. k_h {
							for kcol in 0 .. k_w {
								ih := oh * stride_h + krow - pad_h
								iw := ow * stride_w + kcol - pad_w
								if ih < 0 || ih >= in_h || iw < 0 || iw >= in_w {
									continue
								}
								in_idx := ((b * in_ch + ic) * in_h + ih) * in_w + iw
								k_idx := ((oc * in_ch + ic) * k_h + krow) * k_w + kcol
								sum += input[in_idx] * kernel[k_idx]
							}
						}
					}
					out_idx := ((b * out_ch + oc) * out_h + oh) * out_w + ow
					out[out_idx] = sum
				}
			}
		}
	}
	return out
}

fn layernorm_test_data(n int, seed int) []f64 {
	mut out := []f64{len: n}
	for i in 0 .. n {
		out[i] = math.sin(f64(i * 7 + seed) * 0.37) * 3.0 + f64((i + seed) % 5) - 1.5
	}
	return out
}

fn test_layernorm_rows_cuda_matches_cpu_reference_f64_and_f32() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	assert layernorm_cuda_gpu_available(dev)
	// Non-power-of-two widths, single column, wide rows (multi-pass per thread), several eps.
	shapes := [[1, 1], [3, 7], [4, 33], [2, 100], [5, 257], [3, 1000], [2, 4099], [64, 768]]
	for shape in shapes {
		rows, cols := shape[0], shape[1]
		for eps in [1e-5, 1e-12, 1e-2] {
			x := layernorm_test_data(rows * cols, rows)
			gamma := layernorm_test_data(cols, 11)
			beta := layernorm_test_data(cols, 29)
			opts := LayerNormOptions{
				eps:                eps
				allow_cpu_fallback: false
			}
			want := layernorm_rows_cpu_f64(x, gamma, beta, rows, cols, eps)!
			got := layernorm_rows_cuda(dev, x, gamma, beta, rows, cols, opts)!
			for i in 0 .. want.len {
				assert math.abs(got[i] - want[i]) < 1e-12, 'f64 ${rows}x${cols} eps=${eps} idx ${i}: ${got[i]} vs ${want[i]}'
			}
			x32 := x.map(f32(it))
			g32 := gamma.map(f32(it))
			b32 := beta.map(f32(it))
			want32 := layernorm_rows_cpu_f64(x32.map(f64(it)), g32.map(f64(it)), b32.map(f64(it)),
				rows, cols, eps)!
			got32 := layernorm_rows_f32_cuda(dev, x32, g32, b32, rows, cols, opts)!
			for i in 0 .. want32.len {
				tol := 1e-6 * (1.0 + math.abs(want32[i]))
				assert math.abs(f64(got32[i]) - want32[i]) < tol, 'f32 ${rows}x${cols} eps=${eps} idx ${i}: ${got32[i]} vs ${want32[i]}'
			}
		}
	}
}

// Widths around the warp (<= 32*NE) / block-kernel cut-overs, non-multiples of the vector
// width, and large-magnitude inputs (offset >> std, huge scale) that break E[x^2]-E[x]^2.
fn test_layernorm_rows_cuda_widths_and_large_magnitude() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	dev := cuda.get_default_device()!
	assert layernorm_cuda_gpu_available(dev)
	widths := [1, 2, 3, 4, 31, 32, 33, 64, 65, 127, 128, 129, 255, 256, 512, 513, 1023, 1024, 1025,
		2048, 4099, 12289]
	for cols in widths {
		for mode in 0 .. 4 {
			rows := 9
			mut x := layernorm_test_data(rows * cols, cols)
			for i in 0 .. x.len {
				match mode {
					1 { x[i] = 1e5 + x[i] }
					2 { x[i] = x[i] * 1e12 }
					3 { x[i] = x[i] * 1e17 } // f32 squares overflow: f64 fallback path
					else {}
				}
			}
			gamma := layernorm_test_data(cols, 11)
			beta := layernorm_test_data(cols, 29)
			opts := LayerNormOptions{
				allow_cpu_fallback: false
			}
			// mode 1: the naive CPU reference itself carries ~1e-10 mean error at offset 1e5.
			tol64 := if mode == 1 { 1e-9 } else { 1e-12 }
			want := layernorm_rows_cpu_f64(x, gamma, beta, rows, cols, opts.eps)!
			got := layernorm_rows_cuda(dev, x, gamma, beta, rows, cols, opts)!
			for i in 0 .. want.len {
				assert math.abs(got[i] - want[i]) < tol64 * (1.0 + math.abs(want[i])), 'f64 ${rows}x${cols} mode=${mode} idx ${i}: ${got[i]} vs ${want[i]}'
			}
			x32 := x.map(f32(it))
			g32 := gamma.map(f32(it))
			b32 := beta.map(f32(it))
			want32 := layernorm_rows_cpu_f64(x32.map(f64(it)), g32.map(f64(it)), b32.map(f64(it)),
				rows, cols, opts.eps)!
			got32 := layernorm_rows_f32_cuda(dev, x32, g32, b32, rows, cols, opts)!
			for i in 0 .. want32.len {
				tol := 1e-6 * (1.0 + math.abs(want32[i]))
				assert math.abs(f64(got32[i]) - want32[i]) < tol, 'f32 ${rows}x${cols} mode=${mode} idx ${i}: ${got32[i]} vs ${want32[i]}'
			}
		}
	}
}

fn test_layernorm_rows_cuda_reuses_device_pool() ! {
	if os.getenv('VSL_TEST_CUDA') != '1' {
		return
	}
	mut dev := cuda.get_default_device()!
	defer {
		dev.release() or {}
	}
	x := layernorm_test_data(8 * 64, 3)
	gamma := layernorm_test_data(64, 5)
	beta := layernorm_test_data(64, 9)
	layernorm_rows_cuda(dev, x, gamma, beta, 8, 64, LayerNormOptions{})!
	misses := dev.pool_stats().cache_misses
	for _ in 0 .. 5 {
		layernorm_rows_cuda(dev, x, gamma, beta, 8, 64, LayerNormOptions{})!
	}
	assert dev.pool_stats().cache_misses == misses
	assert dev.pool_stats().active_bytes == 0
}

fn test_layernorm_rows_cuda_strict_mode_errors_without_gpu_kernel() {
	dev := &cuda.CudaDevice{}
	x := [1.0, 2.0, 3.0, 4.0]
	g := [1.0, 1.0]
	b := [0.0, 0.0]
	if _ := layernorm_rows_cuda(dev, x, g, b, 2, 2, LayerNormOptions{ allow_cpu_fallback: false }) {
		assert false, 'strict mode must not fall back to the CPU'
	}
	got := layernorm_rows_cuda(dev, x, g, b, 2, 2, LayerNormOptions{})!
	assert got == layernorm_rows_cpu_f64(x, g, b, 2, 2, 1e-5)!
}

fn test_layernorm_rows_cuda_rejects_invalid_parameters() {
	dev := &cuda.CudaDevice{}
	x := [1.0, 2.0, 3.0, 4.0]
	g := [1.0, 1.0]
	b := [0.0, 0.0]
	if _ := layernorm_rows_cuda(dev, x, g, b, 0, 2, LayerNormOptions{}) {
		assert false, 'rows=0 must fail'
	}
	if _ := layernorm_rows_cuda(dev, x, g, b, 2, 3, LayerNormOptions{}) {
		assert false, 'x length mismatch must fail'
	}
	if _ := layernorm_rows_cuda(dev, x, [1.0], b, 2, 2, LayerNormOptions{}) {
		assert false, 'gamma length mismatch must fail'
	}
	if _ := layernorm_rows_cuda(dev, x, g, [0.0, 0.0, 0.0], 2, 2, LayerNormOptions{}) {
		assert false, 'beta length mismatch must fail'
	}
	if _ := layernorm_rows_cuda(dev, x, g, b, 2, 2, LayerNormOptions{ eps: -1.0 }) {
		assert false, 'negative eps must fail'
	}
	if _ := layernorm_rows_f32_cuda(dev, [f32(1), 2], [f32(1)], [f32(0), 0], 1, 2, LayerNormOptions{}) {
		assert false, 'f32 gamma mismatch must fail'
	}
}
