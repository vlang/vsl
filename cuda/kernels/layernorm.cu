// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
//
// V-owned CUDA LayerNorm forward kernels (cuDNN 9 has no cudnnLayerNormForward).
// Regenerate the embedded PTX with `cuda/kernels/build_ptx.sh`.
//
// y = (x - mean) / sqrt(var + eps) * gamma + beta   (biased variance), row-major [rows, cols].
//
// Two kernel families, chosen on the host by row width:
//  * vsl_layernorm_warp_<T>_<NE>: one warp per row, the row lives in registers (NE elements
//    per lane), so x is read from global memory exactly once. For cols <= 32 * NE.
//  * vsl_layernorm_block_<T>: one block per row (grid-stride over rows), the row is cached in
//    dynamic shared memory when it fits (otherwise re-read through L2).
//
// Numerics: corrected two-pass algorithm. Pass 1 gives an approximate mean m0, pass 2 gives
// S1 = sum(x - m0) and S2 = sum((x - m0)^2); then mean = m0 + S1/n and
// var = (S2 - S1^2/n) / n. This is stable for large-magnitude inputs (no E[x^2] - E[x]^2).
// Per-lane partial sums use T; every cross-lane / cross-thread reduction is done in f64 so the
// f32 result tracks the f64 CPU reference. f32 squared deviations are accumulated per lane in
// f32 (GeForce f64 throughput is 1/64 of f32 and would dominate); when the row's S2 leaves
// [1e-30, 1e30] (possible f32 overflow/underflow) the row is recomputed with f64 squares.
//
// Vectorised (float4 / double2) loads and stores are used when cols is a multiple of the
// vector width and x, y, gamma and beta are 16-byte aligned; otherwise a coalesced scalar
// path runs (any width, including 1).

template <typename T> struct Vec4;
template <> struct Vec4<float> { typedef float4 type; static const int n = 4; };
template <> struct Vec4<double> { typedef double2 type; static const int n = 2; };

template <typename R>
__device__ __forceinline__ R warp_sum(R v) {
#pragma unroll
	for (int o = 16; o > 0; o >>= 1) {
		v += __shfl_xor_sync(0xffffffffu, v, o);
	}
	return v;
}

// Sums a and b across the block; every thread receives the result. red needs 64 doubles.
template <typename R>
__device__ __forceinline__ void block_sum2(R& a, R& b, double* red) {
	a = warp_sum<R>(a);
	b = warp_sum<R>(b);
	const unsigned lane = threadIdx.x & 31u;
	const unsigned warp = threadIdx.x >> 5;
	const unsigned nwarps = blockDim.x >> 5;
	__syncthreads();
	if (lane == 0) {
		red[warp] = (double)a;
		red[32 + warp] = (double)b;
	}
	__syncthreads();
	a = lane < nwarps ? (R)red[lane] : (R)0;
	b = lane < nwarps ? (R)red[32 + lane] : (R)0;
	a = warp_sum<R>(a);
	b = warp_sum<R>(b);
}

template <typename T>
__device__ __forceinline__ bool aligned16(const T* p) {
	return (((size_t)p) & 15u) == 0;
}

// Final per-element map. d = x - m0 (in T); dl = S1/n correction; sc = inv_std.
template <typename T>
__device__ __forceinline__ T ln_out(T d, T dl, T sc, T g, T b) {
	return ((d - dl) * sc) * g + b;
}

struct RowStats {
	double mean_corr; // S1 / n
	double inv_std;
};

__device__ __forceinline__ bool s2_suspect(double s2) {
	return !(s2 > 1e-30 && s2 < 1e30);
}

// Cheap stats in T (f32 rows): the cross-lane reductions and the f64 sqrt/div chain are
// expensive on GeForce (1/64 f64 rate), and s1 ~ 0 after centring on m0.
template <typename T>
__device__ __forceinline__ void finish_t(T s1, T s2, int cols, double eps, T& dl, T& sc) {
	const T n = (T)cols;
	T var = (s2 - s1 * s1 / n) / n;
	var = var > (T)0 ? var : (T)0;
	dl = s1 / n;
	sc = (T)1 / sqrt(var + (T)eps);
}

__device__ __forceinline__ RowStats finish_stats(double s1, double s2, int cols, double eps) {
	const double n = (double)cols;
	double var = (s2 - s1 * s1 / n) / n;
	var = var > 0.0 ? var : 0.0;
	RowStats r;
	r.mean_corr = s1 / n;
	r.inv_std = 1.0 / sqrt(var + eps);
	return r;
}

// ---------------------------------------------------------------- warp per row

// V = vector width (1 = scalar path), NE = elements per lane (NE % V == 0).
template <typename T, int V, int NE>
__device__ __forceinline__ void ln_warp_body(const T* __restrict__ x, const T* __restrict__ gamma,
	const T* __restrict__ beta, T* __restrict__ y, int rows, int cols, double eps) {
	typedef typename Vec4<T>::type VT;
	const int lane = threadIdx.x & 31;
	const int warp = (blockIdx.x * blockDim.x + threadIdx.x) >> 5;
	const int nwarps = (gridDim.x * blockDim.x) >> 5;
	constexpr int NS = NE / V; // vector slots per lane
	T gr[NE], br[NE];
	// element index of register k for this lane
	auto idx = [&](int k) { return V == 1 ? lane + 32 * k : (lane + 32 * (k / V)) * V + (k % V); };
	// gamma / beta stay in registers across rows
#pragma unroll
	for (int k = 0; k < NE; k++) {
		const int i = idx(k);
		gr[k] = i < cols ? gamma[i] : (T)0;
		br[k] = i < cols ? beta[i] : (T)0;
	}
	for (int row = warp; row < rows; row += nwarps) {
		const T* xr = x + (size_t)row * cols;
		T* yr = y + (size_t)row * cols;
		T r[NE];
		if (V > 1) {
#pragma unroll
			for (int j = 0; j < NS; j++) {
				const int v = lane + 32 * j;
				VT t;
				if (v * V < cols) {
					t = ((const VT*)xr)[v];
				} else {
					t = VT();
				}
				const T* e = (const T*)&t;
#pragma unroll
				for (int c = 0; c < V; c++) r[j * V + c] = e[c];
			}
		} else {
#pragma unroll
			for (int k = 0; k < NE; k++) {
				const int i = idx(k);
				r[k] = i < cols ? xr[i] : (T)0;
			}
		}
		T p = (T)0;
#pragma unroll
		for (int k = 0; k < NE; k++) p += r[k];
		const T m0 = warp_sum<T>(p) / (T)cols;
		T q1 = (T)0;
		T q2 = (T)0;
#pragma unroll
		for (int k = 0; k < NE; k++) {
			const T d = idx(k) < cols ? r[k] - m0 : (T)0;
			q1 += d;
			q2 += d * d;
		}
		const T s1 = warp_sum<T>(q1);
		const T s2 = warp_sum<T>(q2);
		T dl, sc;
		if (sizeof(T) == 4 && s2_suspect((double)s2)) { // uniform across the warp
			double q2d = 0.0;
#pragma unroll
			for (int k = 0; k < NE; k++) {
				const double d = idx(k) < cols ? (double)(r[k] - m0) : 0.0;
				q2d += d * d;
			}
			const RowStats st = finish_stats((double)s1, warp_sum<double>(q2d), cols, eps);
			dl = (T)st.mean_corr;
			sc = (T)st.inv_std;
		} else {
			finish_t<T>(s1, s2, cols, eps, dl, sc);
		}
		T o[NE];
#pragma unroll
		for (int k = 0; k < NE; k++) o[k] = ln_out<T>(r[k] - m0, dl, sc, gr[k], br[k]);
		if (V > 1) {
#pragma unroll
			for (int j = 0; j < NS; j++) {
				const int v = lane + 32 * j;
				if (v * V < cols) {
					VT t;
					T* e = (T*)&t;
#pragma unroll
					for (int c = 0; c < V; c++) e[c] = o[j * V + c];
					((VT*)yr)[v] = t;
				}
			}
		} else {
#pragma unroll
			for (int k = 0; k < NE; k++) {
				const int i = idx(k);
				if (i < cols) yr[i] = o[k];
			}
		}
	}
}

template <typename T, int NE>
__device__ __forceinline__ void ln_warp(const T* x, const T* gamma, const T* beta, T* y, int rows,
	int cols, double eps) {
	constexpr int V = (NE >= Vec4<T>::n) ? Vec4<T>::n : 1;
	const bool vec = V > 1 && (cols % V) == 0 && aligned16(x) && aligned16(y) && aligned16(gamma)
		&& aligned16(beta);
	if (vec) {
		ln_warp_body<T, V, NE>(x, gamma, beta, y, rows, cols, eps);
	} else {
		ln_warp_body<T, 1, NE>(x, gamma, beta, y, rows, cols, eps);
	}
}

#define VSL_LN_WARP(T, TN, NE) \
	extern "C" __global__ void __launch_bounds__(128) vsl_layernorm_warp_##TN##_##NE( \
		const T* x, const T* gamma, const T* beta, T* y, int rows, int cols, double eps) { \
		ln_warp<T, NE>(x, gamma, beta, y, rows, cols, eps); \
	}

VSL_LN_WARP(float, f32, 1)
VSL_LN_WARP(float, f32, 2)
VSL_LN_WARP(float, f32, 4)
VSL_LN_WARP(float, f32, 8)
VSL_LN_WARP(float, f32, 16)
VSL_LN_WARP(float, f32, 32)
VSL_LN_WARP(double, f64, 1)
VSL_LN_WARP(double, f64, 2)
VSL_LN_WARP(double, f64, 4)
VSL_LN_WARP(double, f64, 8)
VSL_LN_WARP(double, f64, 16)

// ---------------------------------------------------------------- block per row

// cache != 0: the row is staged in dynamic shared memory (cols * sizeof(T) bytes).
template <typename T, int V>
__device__ __forceinline__ void ln_block_body(const T* __restrict__ x, const T* __restrict__ gamma,
	const T* __restrict__ beta, T* __restrict__ y, int rows, int cols, double eps, int cache) {
	typedef typename Vec4<T>::type VT;
	extern __shared__ __align__(16) unsigned char smem_raw[];
	__shared__ double red[64];
	T* row = (T*)smem_raw;
	const int tid = threadIdx.x;
	const int bs = blockDim.x;
	const int nv = cols / V; // V == 1 or cols % V == 0, so there is no tail
	for (int r = blockIdx.x; r < rows; r += gridDim.x) {
		const T* xr = x + (size_t)r * cols;
		T* yr = y + (size_t)r * cols;
		// pass 1: approximate mean
		double sum = 0.0;
		for (int v = tid; v < nv; v += bs) {
			T p = (T)0;
			if (V > 1) {
				const VT t = ((const VT*)xr)[v];
				const T* e = (const T*)&t;
#pragma unroll
				for (int c = 0; c < V; c++) p += e[c];
				if (cache) ((VT*)row)[v] = t;
			} else {
				p = xr[v];
				if (cache) row[v] = p;
			}
			sum += (double)p;
		}
		T tsum = (T)sum, tzero = (T)0;
		block_sum2<T>(tsum, tzero, red);
		const T m0 = tsum / (T)cols;
		// pass 2: corrected second moment around m0 (second attempt: f64 squares, f32 only)
		double s1 = 0.0, s2 = 0.0;
		bool attempt_used_f64 = false;
		for (int attempt = 0; attempt < 2; attempt++) {
			attempt_used_f64 = attempt == 1;
			s1 = 0.0;
			s2 = 0.0;
			for (int v = tid; v < nv; v += bs) {
				T e[V];
				if (V > 1) {
					const VT t = cache ? ((const VT*)row)[v] : ((const VT*)xr)[v];
#pragma unroll
					for (int c = 0; c < V; c++) e[c] = ((const T*)&t)[c];
				} else {
					e[0] = cache ? row[v] : xr[v];
				}
				T q1 = (T)0;
				T q2 = (T)0;
#pragma unroll
				for (int c = 0; c < V; c++) {
					const T d = e[c] - m0;
					q1 += d;
					if (attempt == 0) {
						q2 += d * d;
					} else {
						s2 += (double)d * (double)d;
					}
				}
				s1 += (double)q1;
				if (attempt == 0) s2 += (double)q2;
			}
			if (attempt == 0) {
				T a1 = (T)s1, a2 = (T)s2;
				block_sum2<T>(a1, a2, red);
				s1 = (double)a1;
				s2 = (double)a2;
				if (sizeof(T) != 4 || !s2_suspect(s2)) break; // uniform: block totals
			} else {
				block_sum2<double>(s1, s2, red);
			}
		}
		T dl, sc;
		if (attempt_used_f64) {
			const RowStats st = finish_stats(s1, s2, cols, eps);
			dl = (T)st.mean_corr;
			sc = (T)st.inv_std;
		} else {
			finish_t<T>((T)s1, (T)s2, cols, eps, dl, sc);
		}
		// pass 3: write
		for (int v = tid; v < nv; v += bs) {
			T e[V];
			T g[V], b[V];
			if (V > 1) {
				const VT t = cache ? ((const VT*)row)[v] : ((const VT*)xr)[v];
				const VT gt = ((const VT*)gamma)[v];
				const VT bt = ((const VT*)beta)[v];
#pragma unroll
				for (int c = 0; c < V; c++) {
					e[c] = ((const T*)&t)[c];
					g[c] = ((const T*)&gt)[c];
					b[c] = ((const T*)&bt)[c];
				}
			} else {
				e[0] = cache ? row[v] : xr[v];
				g[0] = gamma[v];
				b[0] = beta[v];
			}
			T o[V];
#pragma unroll
			for (int c = 0; c < V; c++) o[c] = ln_out<T>(e[c] - m0, dl, sc, g[c], b[c]);
			if (V > 1) {
				VT t;
#pragma unroll
				for (int c = 0; c < V; c++) ((T*)&t)[c] = o[c];
				((VT*)yr)[v] = t;
			} else {
				yr[v] = o[0];
			}
		}
		__syncthreads(); // row cache / red reuse on the next row
	}
}

template <typename T>
__device__ __forceinline__ void ln_block(const T* x, const T* gamma, const T* beta, T* y, int rows,
	int cols, double eps, int cache) {
	constexpr int V = Vec4<T>::n;
	const bool vec = (cols % V) == 0 && aligned16(x) && aligned16(y) && aligned16(gamma)
		&& aligned16(beta);
	if (vec) {
		ln_block_body<T, V>(x, gamma, beta, y, rows, cols, eps, cache);
	} else {
		ln_block_body<T, 1>(x, gamma, beta, y, rows, cols, eps, cache);
	}
}

extern "C" __global__ void vsl_layernorm_block_f32(const float* x, const float* gamma,
	const float* beta, float* y, int rows, int cols, double eps, int cache) {
	ln_block<float>(x, gamma, beta, y, rows, cols, eps, cache);
}

extern "C" __global__ void vsl_layernorm_block_f64(const double* x, const double* gamma,
	const double* beta, double* y, int rows, int cols, double eps, int cache) {
	ln_block<double>(x, gamma, beta, y, rows, cols, eps, cache);
}
