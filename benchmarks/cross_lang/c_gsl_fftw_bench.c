#include <gsl/gsl_blas.h>
#include <gsl/gsl_cblas.h>
#include <gsl/gsl_errno.h>
#include <gsl/gsl_linalg.h>
#include <gsl/gsl_odeiv2.h>
#include <gsl/gsl_sf_exp.h>
#include <gsl/gsl_sf_log.h>
#include <gsl/gsl_spblas.h>
#include <gsl/gsl_spmatrix.h>
#include <gsl/gsl_vector.h>
#include <gsl/gsl_version.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static double now_ms(void) {
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (double)ts.tv_sec * 1e3 + (double)ts.tv_nsec / 1e6;
}

static int cmp_double(const void *a, const void *b) {
	double x = *(const double *)a, y = *(const double *)b;
	return (x > y) - (x < y);
}

static double median_ms(double *arr, int n) {
	qsort(arr, (size_t)n, sizeof(double), cmp_double);
	return arr[n / 2];
}

static void bench_dgemm(void) {
	const int sizes[3] = {256, 512, 1024};
	for (int s = 0; s < 3; ++s) {
		int n = sizes[s];
		size_t nn = (size_t)n * (size_t)n;
		double *a = (double *)malloc(nn * sizeof(double));
		double *b = (double *)malloc(nn * sizeof(double));
		double *c = (double *)calloc(nn, sizeof(double));
		for (int i = 0; i < n; ++i) {
			for (int j = 0; j < n; ++j) {
				a[(size_t)i * n + j] = (double)((i + j) % 7) * 0.01;
				b[(size_t)i * n + j] = (double)((i * j) % 5) * 0.02;
			}
		}
		int warmups = 2;
		int reps = (n >= 1024) ? 5 : 7;
		for (int w = 0; w < warmups; ++w) {
			cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, n, n, n, 1.0, a, n, b, n, 0.0, c, n);
		}
		double samples[16];
		for (int r = 0; r < reps; ++r) {
			double t0 = now_ms();
			cblas_dgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, n, n, n, 1.0, a, n, b, n, 0.0, c, n);
			samples[r] = now_ms() - t0;
		}
		double med = median_ms(samples, reps);
		double gflops = (2.0 * (double)n * (double)n * (double)n) / (med * 1e6);
		double checksum = 0.0;
		for (int i = 0; i < n; ++i) checksum += c[(size_t)i * n + i];
		printf("{\"impl\":\"gsl\",\"suite\":\"dgemm\",\"case\":\"dgemm_%d\",\"n\":%d,\"median_ms\":%.6f,\"gflops\":%.3f,\"checksum\":%.6f,\"gsl_version\":\"%s\"}\n",
			n, n, med, gflops, checksum, GSL_VERSION);
		free(a);
		free(b);
		free(c);
	}
}

static void bench_dgesv(void) {
	const int sizes[3] = {128, 256, 512};
	for (int s = 0; s < 3; ++s) {
		int n = sizes[s];
		gsl_matrix *a0 = gsl_matrix_alloc((size_t)n, (size_t)n);
		gsl_matrix *a = gsl_matrix_alloc((size_t)n, (size_t)n);
		gsl_vector *b0 = gsl_vector_alloc((size_t)n);
		gsl_vector *x = gsl_vector_alloc((size_t)n);
		gsl_permutation *perm = gsl_permutation_alloc((size_t)n);
		for (int i = 0; i < n; ++i) {
			for (int j = 0; j < n; ++j) {
				double v = (i == j) ? ((double)n + 1.0) : ((double)((i + j) % 7) * 0.01);
				gsl_matrix_set(a0, (size_t)i, (size_t)j, v);
			}
			gsl_vector_set(b0, (size_t)i, (double)((i % 13) + 1) * 0.25);
		}
		int warmups = 2;
		int reps = (n >= 512) ? 5 : 9;
		int signum = 0;
		for (int w = 0; w < warmups; ++w) {
			gsl_matrix_memcpy(a, a0);
			gsl_linalg_LU_decomp(a, perm, &signum);
			gsl_linalg_LU_solve(a, perm, b0, x);
		}
		double samples[16];
		for (int r = 0; r < reps; ++r) {
			gsl_matrix_memcpy(a, a0);
			double t0 = now_ms();
			gsl_linalg_LU_decomp(a, perm, &signum);
			gsl_linalg_LU_solve(a, perm, b0, x);
			samples[r] = now_ms() - t0;
		}
		double med = median_ms(samples, reps);
		double checksum = 0.0;
		for (int i = 0; i < n; ++i) checksum += gsl_vector_get(x, (size_t)i);
		printf("{\"impl\":\"gsl\",\"suite\":\"dgesv\",\"case\":\"dgesv_%d\",\"n\":%d,\"median_ms\":%.6f,\"checksum\":%.6f}\n",
			n, n, med, checksum);
		gsl_permutation_free(perm);
		gsl_vector_free(x);
		gsl_vector_free(b0);
		gsl_matrix_free(a);
		gsl_matrix_free(a0);
	}
}

static gsl_spmatrix *build_laplacian_2d_csr(int rows, int cols) {
	size_t n = (size_t)rows * (size_t)cols;
	gsl_spmatrix *coo = gsl_spmatrix_alloc_nzmax(n, n, 5 * n, GSL_SPMATRIX_COO);
	for (int r = 0; r < rows; ++r) {
		for (int c = 0; c < cols; ++c) {
			size_t idx = (size_t)r * (size_t)cols + (size_t)c;
			if (r > 0) gsl_spmatrix_set(coo, idx, idx - (size_t)cols, -1.0);
			if (c > 0) gsl_spmatrix_set(coo, idx, idx - 1, -1.0);
			gsl_spmatrix_set(coo, idx, idx, 4.0);
			if (c + 1 < cols) gsl_spmatrix_set(coo, idx, idx + 1, -1.0);
			if (r + 1 < rows) gsl_spmatrix_set(coo, idx, idx + (size_t)cols, -1.0);
		}
	}
	gsl_spmatrix *csr = gsl_spmatrix_crs(coo);
	gsl_spmatrix_free(coo);
	return csr;
}

static int gsl_cg_solve(const gsl_spmatrix *A, const gsl_vector *b, gsl_vector *x,
	double tol, int max_iter, double *out_res) {
	size_t n = b->size;
	gsl_vector *r = gsl_vector_alloc(n);
	gsl_vector *p = gsl_vector_alloc(n);
	gsl_vector *ap = gsl_vector_alloc(n);
	gsl_vector_set_zero(x);
	gsl_vector_memcpy(r, b);
	gsl_vector_memcpy(p, b);
	double rho = 0.0;
	gsl_blas_ddot(r, r, &rho);
	double norm_b = sqrt(rho);
	double target = tol * norm_b;
	int iters = 0;
	for (int k = 0; k < max_iter; ++k) {
		if (sqrt(rho) <= target) break;
		gsl_spblas_dgemv(CblasNoTrans, 1.0, A, p, 0.0, ap);
		double curv = 0.0;
		gsl_blas_ddot(p, ap, &curv);
		if (curv <= 0.0) break;
		double alpha = rho / curv;
		gsl_blas_daxpy(alpha, p, x);
		gsl_blas_daxpy(-alpha, ap, r);
		double next_rho = 0.0;
		gsl_blas_ddot(r, r, &next_rho);
		iters = k + 1;
		if (sqrt(next_rho) <= target) {
			rho = next_rho;
			break;
		}
		double beta = next_rho / rho;
		gsl_vector_scale(p, beta);
		gsl_blas_daxpy(1.0, r, p);
		rho = next_rho;
	}
	*out_res = sqrt(rho);
	gsl_vector_free(ap);
	gsl_vector_free(p);
	gsl_vector_free(r);
	return iters;
}

static void bench_sparse(void) {
	const int grids[2][2] = {{100, 100}, {200, 500}};
	for (int g = 0; g < 2; ++g) {
		int rows = grids[g][0], cols = grids[g][1];
		size_t n = (size_t)rows * (size_t)cols;
		gsl_spmatrix *csr = build_laplacian_2d_csr(rows, cols);
		gsl_vector *x = gsl_vector_alloc(n);
		gsl_vector *y = gsl_vector_alloc(n);
		gsl_vector *b = gsl_vector_alloc(n);
		for (size_t i = 0; i < n; ++i) {
			gsl_vector_set(x, i, (double)((i % 17) + 1) * 0.05);
			gsl_vector_set(b, i, 1.0);
		}
		int spmv_inner = (n <= 10000) ? 100 : 20;
		int spmv_reps = 9;
		for (int w = 0; w < 3; ++w) gsl_spblas_dgemv(CblasNoTrans, 1.0, csr, x, 0.0, y);
		double spmv_samples[16];
		for (int r = 0; r < spmv_reps; ++r) {
			double t0 = now_ms();
			for (int k = 0; k < spmv_inner; ++k) {
				gsl_spblas_dgemv(CblasNoTrans, 1.0, csr, x, 0.0, y);
			}
			spmv_samples[r] = (now_ms() - t0) / (double)spmv_inner;
		}
		double spmv_med = median_ms(spmv_samples, spmv_reps);
		double spmv_sum = 0.0;
		for (size_t i = 0; i < n; ++i) spmv_sum += gsl_vector_get(y, i);
		printf("{\"impl\":\"gsl\",\"suite\":\"sparse_spmv\",\"case\":\"spmv_%zu\",\"n\":%zu,\"median_ms\":%.6f,\"nnz\":%zu,\"checksum\":%.6f}\n",
			n, n, spmv_med, gsl_spmatrix_nnz(csr), spmv_sum);

		int cg_reps = (n <= 10000) ? 7 : 5;
		double res_norm = 0.0;
		int iters = gsl_cg_solve(csr, b, y, 1e-8, 2000, &res_norm);
		double cg_samples[16];
		for (int r = 0; r < cg_reps; ++r) {
			double t0 = now_ms();
			iters = gsl_cg_solve(csr, b, y, 1e-8, 2000, &res_norm);
			cg_samples[r] = now_ms() - t0;
		}
		double cg_med = median_ms(cg_samples, cg_reps);
		double cg_sum = 0.0;
		for (size_t i = 0; i < n; ++i) cg_sum += gsl_vector_get(y, i);
		printf("{\"impl\":\"gsl\",\"suite\":\"sparse_cg\",\"case\":\"cg_%zu\",\"n\":%zu,\"median_ms\":%.6f,\"iterations\":%d,\"residual_norm\":%.6e,\"checksum\":%.6f}\n",
			n, n, cg_med, iters, res_norm, cg_sum);

		gsl_vector_free(b);
		gsl_vector_free(y);
		gsl_vector_free(x);
		gsl_spmatrix_free(csr);
	}
}

static unsigned long ode_calls = 0;

static int lotka(double t, const double y[], double f[], void *p) {
	(void)t;
	(void)p;
	ode_calls++;
	f[0] = 1.5 * y[0] - y[0] * y[1];
	f[1] = y[0] * y[1] - 3.0 * y[1];
	return GSL_SUCCESS;
}

static void bench_ode(void) {
	gsl_odeiv2_system sys = {lotka, NULL, 2, NULL};
	double y[2];
	const int reps = 100;
	unsigned long calls = 0;
	unsigned long steps = 0;
	for (int w = 0; w < 5; ++w) {
		gsl_odeiv2_driver *d = gsl_odeiv2_driver_alloc_y_new(&sys, gsl_odeiv2_step_rkf45, 1e-3, 1e-10, 1e-8);
		y[0] = 10.0;
		y[1] = 5.0;
		double t = 0.0;
		ode_calls = 0;
		gsl_odeiv2_driver_apply(d, &t, 10.0, y);
		calls = ode_calls;
		steps = d->n;
		gsl_odeiv2_driver_free(d);
	}
	double samples[128];
	for (int r = 0; r < reps; ++r) {
		gsl_odeiv2_driver *d = gsl_odeiv2_driver_alloc_y_new(&sys, gsl_odeiv2_step_rkf45, 1e-3, 1e-10, 1e-8);
		y[0] = 10.0;
		y[1] = 5.0;
		double t = 0.0;
		double t0 = now_ms();
		gsl_odeiv2_driver_apply(d, &t, 10.0, y);
		samples[r] = now_ms() - t0;
		gsl_odeiv2_driver_free(d);
	}
	double med = median_ms(samples, reps);
	printf("{\"impl\":\"gsl\",\"suite\":\"ode\",\"case\":\"lotka_rkf45\",\"n\":2,\"median_ms\":%.6f,\"n_calls\":%lu,\"n_steps\":%lu,\"y0\":%.9f,\"y1\":%.9f}\n",
		med, calls, steps, y[0], y[1]);
}

static void bench_vmath(void) {
	const int n = 1048576;
	double *xs = (double *)malloc((size_t)n * sizeof(double));
	double *pos = (double *)malloc((size_t)n * sizeof(double));
	double *dst = (double *)malloc((size_t)n * sizeof(double));
	for (int i = 0; i < n; ++i) {
		double t = (double)i / (double)n;
		xs[i] = -8.0 + 16.0 * t;
		pos[i] = 0.001 + 1000.0 * t;
	}
	const int reps = 21;
	for (int w = 0; w < 3; ++w) {
		for (int i = 0; i < n; ++i) dst[i] = gsl_sf_exp(xs[i]);
		for (int i = 0; i < n; ++i) dst[i] = gsl_sf_log(pos[i]);
	}
	double exp_samples[32];
	for (int r = 0; r < reps; ++r) {
		double t0 = now_ms();
		for (int i = 0; i < n; ++i) dst[i] = gsl_sf_exp(xs[i]);
		exp_samples[r] = now_ms() - t0;
	}
	double exp_med = median_ms(exp_samples, reps);
	double exp_sum = 0.0;
	for (int i = 0; i < n; ++i) exp_sum += dst[i];
	printf("{\"impl\":\"gsl\",\"suite\":\"vmath\",\"case\":\"exp_f64_1m\",\"n\":%d,\"median_ms\":%.6f,\"ns_per_elem\":%.3f,\"checksum\":%.6f}\n",
		n, exp_med, (exp_med * 1e6) / (double)n, exp_sum);

	double log_samples[32];
	for (int r = 0; r < reps; ++r) {
		double t0 = now_ms();
		for (int i = 0; i < n; ++i) dst[i] = gsl_sf_log(pos[i]);
		log_samples[r] = now_ms() - t0;
	}
	double log_med = median_ms(log_samples, reps);
	double log_sum = 0.0;
	for (int i = 0; i < n; ++i) log_sum += dst[i];
	printf("{\"impl\":\"gsl\",\"suite\":\"vmath\",\"case\":\"log_f64_1m\",\"n\":%d,\"median_ms\":%.6f,\"ns_per_elem\":%.3f,\"checksum\":%.6f}\n",
		n, log_med, (log_med * 1e6) / (double)n, log_sum);

	free(dst);
	free(pos);
	free(xs);
}

int main(int argc, char **argv) {
	const char *which = (argc > 1) ? argv[1] : "all";
	gsl_set_error_handler_off();
	if (!strcmp(which, "all") || !strcmp(which, "dgemm")) bench_dgemm();
	if (!strcmp(which, "all") || !strcmp(which, "dgesv")) bench_dgesv();
	if (!strcmp(which, "all") || !strcmp(which, "sparse")) bench_sparse();
	if (!strcmp(which, "all") || !strcmp(which, "ode")) bench_ode();
	if (!strcmp(which, "all") || !strcmp(which, "vmath")) bench_vmath();
	return 0;
}
