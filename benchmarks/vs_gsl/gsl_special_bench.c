/* GSL side of the special-function comparison (see special_bench.v).
 *
 * Build: gcc -O3 -o gsl_special_bench gsl_special_bench.c $(pkg-config --cflags --libs gsl) -lm
 * Usage: gsl_special_bench [case|all]
 *
 * Same grid x_i = lo + (hi - lo) * (i + 0.5) / n, warm-ups, repetitions and sampling stride
 * as special_bench.v. Output is `VSLBENCH {json}` lines.
 */
#include <gsl/gsl_errno.h>
#include <gsl/gsl_math.h>
#include <gsl/gsl_sf.h>
#include <gsl/gsl_version.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <time.h>

#define POINTS 100000
#define STRIDE 1009
#define WARMUPS 2
#define REPS 9

typedef double (*eval_fn)(double);

static double f_erf(double x) { return gsl_sf_erf(x); }
static double f_erfc(double x) { return gsl_sf_erfc(x); }
static double f_gamma(double x) { return gsl_sf_gamma(x); }
static double f_lgamma(double x) { return gsl_sf_lngamma(x); }
static double f_digamma(double x) { return gsl_sf_psi(x); }
static double f_j0(double x) { return gsl_sf_bessel_J0(x); }
static double f_j2(double x) { return gsl_sf_bessel_Jn(2, x); }
/* GSL takes the modulus k = sqrt(m); the V and SciPy sides take the parameter m. */
static double f_ellipk(double m) { return gsl_sf_ellint_Kcomp(sqrt(m), GSL_PREC_DOUBLE); }
static double f_gammainc(double x) { return gsl_sf_gamma_inc_P(2.5, x); }
static double f_betainc(double x) { return gsl_sf_beta_inc(2.0, 3.0, x); }

typedef struct {
    const char *name;
    double lo, hi;
    eval_fn fn;
} special_case;

static const special_case CASES[] = {
    {"erf", -4.0, 4.0, f_erf},
    {"erfc", -4.0, 6.0, f_erfc},
    {"gamma", 0.5, 20.0, f_gamma},
    {"lgamma", 0.5, 50.0, f_lgamma},
    {"digamma", 0.5, 50.0, f_digamma},
    {"bessel_j0", 0.1, 50.0, f_j0},
    {"bessel_j2", 0.1, 50.0, f_j2},
    {"ellipk", 0.0, 0.99, f_ellipk},
    {"gammainc_a2.5", 0.01, 15.0, f_gammainc},
    {"betainc_a2_b3", 0.001, 0.999, f_betainc},
};

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1e3 + (double)ts.tv_nsec / 1e6;
}

static int cmp_double(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static void sweep(const special_case *c, double *out) {
    for (int i = 0; i < POINTS; i++) {
        double x = c->lo + (c->hi - c->lo) * ((double)i + 0.5) / (double)POINTS;
        out[i] = c->fn(x);
    }
}

static void run_case(const special_case *c) {
    static double out[POINTS];
    sweep(c, out);
    double checksum = 0.0;
    for (int i = 0; i < POINTS; i++) {
        if (!isfinite(out[i])) {
            printf("VSLBENCH {\"suite\":\"special\",\"case\":\"special_%s_%d\",\"impl\":\"gsl\","
                   "\"status\":\"fail\",\"fail_reason\":\"non-finite value at point %d\"}\n",
                   c->name, POINTS, i);
            return;
        }
        checksum += out[i];
    }
    for (int i = 0; i < WARMUPS; i++) sweep(c, out);
    double samples[REPS], sorted[REPS], total = 0.0;
    for (int i = 0; i < REPS; i++) {
        double t0 = now_ms();
        sweep(c, out);
        samples[i] = now_ms() - t0;
        sorted[i] = samples[i];
        total += samples[i];
    }
    qsort(sorted, REPS, sizeof(double), cmp_double);
    double mean = total / REPS, sq = 0.0;
    for (int i = 0; i < REPS; i++) sq += (samples[i] - mean) * (samples[i] - mean);
    double median = sorted[REPS / 2];
    struct rusage ru;
    getrusage(RUSAGE_SELF, &ru);
    printf("VSLBENCH {\"suite\":\"special\",\"case\":\"special_%s_%d\",\"impl\":\"gsl\",\"status\":\"ok\","
           "\"op\":\"%s\",\"dtype\":\"f64\",\"device\":\"cpu\",\"backend\":\"gsl_sf (libgsl %s)\","
           "\"threads\":\"1\",\"warmups\":%d,\"repetitions\":%d,"
           "\"median_ms\":%.12e,\"mean_ms\":%.12e,\"stddev_ms\":%.12e,\"min_ms\":%.12e,\"max_ms\":%.12e,"
           "\"ns_per_eval\":%.12e,\"checksum\":%.12e,\"converged\":1.0,\"peak_rss_kib\":%ld,"
           "\"check_samples\":[",
           c->name, POINTS, c->name, GSL_VERSION, WARMUPS, REPS, median, mean, sqrt(sq / REPS), sorted[0],
           sorted[REPS - 1], median * 1e6 / POINTS, checksum, ru.ru_maxrss);
    int first = 1;
    for (int i = 0; i < POINTS; i += STRIDE) {
        printf("%s%.12e", first ? "" : ",", out[i]);
        first = 0;
    }
    printf("]}\n");
}

int main(int argc, char **argv) {
    const char *which = argc > 1 ? argv[1] : "all";
    int ran = 0;
    gsl_set_error_handler_off();
    for (size_t i = 0; i < sizeof(CASES) / sizeof(CASES[0]); i++) {
        if (strcmp(which, "all") != 0 && strcmp(which, CASES[i].name) != 0) continue;
        ran = 1;
        run_case(&CASES[i]);
    }
    if (!ran) {
        fprintf(stderr, "unknown case %s\n", which);
        return 2;
    }
    return 0;
}
