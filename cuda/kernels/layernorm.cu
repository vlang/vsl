// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
//
// V-owned CUDA LayerNorm forward kernels (cuDNN 9 has no cudnnLayerNormForward).
// Regenerate the embedded PTX with `cuda/kernels/build_ptx.sh`.
//
// One thread block normalises one row of a row-major [rows, cols] matrix:
//   y = (x - mean) / sqrt(var + eps) * gamma + beta   (biased variance)
// Statistics are accumulated in double precision for both element types so the
// result tracks the CPU reference closely (two-pass mean / variance).
// blockDim.x must be a power of two; dynamic shared memory = blockDim.x * 8 bytes.

template <typename T>
__device__ __forceinline__ double block_sum(double v, double* sh) {
	const unsigned t = threadIdx.x;
	sh[t] = v;
	__syncthreads();
	for (unsigned s = blockDim.x >> 1; s > 0; s >>= 1) {
		if (t < s) {
			sh[t] += sh[t + s];
		}
		__syncthreads();
	}
	const double r = sh[0];
	__syncthreads();
	return r;
}

template <typename T>
__device__ __forceinline__ void layernorm_row(const T* __restrict__ x, const T* __restrict__ gamma,
	const T* __restrict__ beta, T* __restrict__ y, int cols, double eps) {
	extern __shared__ double sh[];
	const size_t base = (size_t)blockIdx.x * (size_t)cols;
	double s = 0.0;
	for (int i = threadIdx.x; i < cols; i += blockDim.x) {
		s += (double)x[base + i];
	}
	const double mean = block_sum<T>(s, sh) / (double)cols;
	double q = 0.0;
	for (int i = threadIdx.x; i < cols; i += blockDim.x) {
		const double d = (double)x[base + i] - mean;
		q += d * d;
	}
	const double var = block_sum<T>(q, sh) / (double)cols;
	const double inv_std = 1.0 / sqrt(var + eps);
	for (int i = threadIdx.x; i < cols; i += blockDim.x) {
		y[base + i] = (T)(((double)x[base + i] - mean) * inv_std * (double)gamma[i] + (double)beta[i]);
	}
}

extern "C" __global__ void vsl_layernorm_f32(const float* x, const float* gamma, const float* beta,
	float* y, int cols, double eps) {
	layernorm_row<float>(x, gamma, beta, y, cols, eps);
}

extern "C" __global__ void vsl_layernorm_f64(const double* x, const double* gamma, const double* beta,
	double* y, int cols, double eps) {
	layernorm_row<double>(x, gamma, beta, y, cols, eps);
}
