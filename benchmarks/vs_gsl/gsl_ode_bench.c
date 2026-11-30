/* GSL side of the ODE comparison (see ode_bench.v).
 *
 * Build: gcc -O3 -o gsl_ode_bench gsl_ode_bench.c $(pkg-config --cflags --libs gsl) -lm
 * Usage: gsl_ode_bench [lotka_volterra|stiff_linear|all]
 *
 * lotka_volterra uses gsl_odeiv2_step_rk2 (embedded 2(3) Runge-Kutta; GSL has no
 * Bogacki-Shampine step, so the method differs from VSL/SciPy RK23) with the adaptive
 * driver at eps_abs 1e-9, eps_rel 1e-6. stiff_linear uses gsl_odeiv2_step_rk1imp (implicit
 * Euler, the same method family as VSL) with an analytic Jacobian, eps_abs 1e-6, eps_rel 1e-4.
 * GSL's driver accepts no initial-step-control parameters beyond the first step hstart.
 */
#include <gsl/gsl_errno.h>
#include <gsl/gsl_odeiv2.h>
#include <gsl/gsl_version.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <time.h>

#define WARMUPS 3
#define REPS 200

static unsigned long n_calls;

static int lotka(double t, const double y[], double f[], void *p) {
    (void)t; (void)p;
    n_calls++;
    f[0] = 1.5 * y[0] - y[0] * y[1];
    f[1] = y[0] * y[1] - 3.0 * y[1];
    return GSL_SUCCESS;
}

static int stiff(double t, const double y[], double f[], void *p) {
    (void)p;
    n_calls++;
    f[0] = -1000.0 * (y[0] - cos(t)) - sin(t);
    return GSL_SUCCESS;
}

static int stiff_jac(double t, const double y[], double *dfdy, double dfdt[], void *p) {
    (void)y; (void)p;
    dfdy[0] = -1000.0;
    dfdt[0] = 1000.0 * sin(t) - cos(t);
    return GSL_SUCCESS;
}

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1e3 + (double)ts.tv_nsec / 1e6;
}

static int cmp_double(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

typedef struct {
    const char *case_id, *op, *shape;
    const gsl_odeiv2_step_type *type;
    gsl_odeiv2_system sys;
    size_t dim;
    double t_end, h0, eps_abs, eps_rel;
    double y0[2];
} job;

static int solve(const job *j, double *y, unsigned long *steps) {
    gsl_odeiv2_driver *d =
        gsl_odeiv2_driver_alloc_y_new(&j->sys, j->type, j->h0, j->eps_abs, j->eps_rel);
    for (size_t i = 0; i < j->dim; i++) y[i] = j->y0[i];
    double t = 0.0;
    int status = gsl_odeiv2_driver_apply(d, &t, j->t_end, y);
    *steps = d->n;
    gsl_odeiv2_driver_free(d);
    return status;
}

static void run(const job *j) {
    double y[2];
    unsigned long steps = 0;
    n_calls = 0;
    int status = solve(j, y, &steps);
    unsigned long calls = n_calls;
    if (status != GSL_SUCCESS) {
        printf("VSLBENCH {\"suite\":\"ode\",\"case\":\"%s\",\"impl\":\"gsl\",\"status\":\"fail\","
               "\"fail_reason\":\"gsl_odeiv2_driver_apply status %d\"}\n", j->case_id, status);
        return;
    }
    double check[2] = {y[0], y[1]};
    for (int i = 0; i < WARMUPS; i++) solve(j, y, &steps);
    double samples[REPS], sorted[REPS], total = 0.0;
    for (int i = 0; i < REPS; i++) {
        double t0 = now_ms();
        solve(j, y, &steps);
        samples[i] = now_ms() - t0;
        sorted[i] = samples[i];
        total += samples[i];
    }
    qsort(sorted, REPS, sizeof(double), cmp_double);
    double mean = total / REPS, sq = 0.0;
    for (int i = 0; i < REPS; i++) sq += (samples[i] - mean) * (samples[i] - mean);
    struct rusage ru;
    getrusage(RUSAGE_SELF, &ru);
    printf("VSLBENCH {\"suite\":\"ode\",\"case\":\"%s\",\"impl\":\"gsl\",\"status\":\"ok\",\"op\":\"%s\","
           "\"dtype\":\"f64\",\"device\":\"cpu\",\"backend\":\"gsl_odeiv2 (libgsl %s)\",\"shape\":\"%s\","
           "\"threads\":\"1\",\"warmups\":%d,\"repetitions\":%d,"
           "\"median_ms\":%.12e,\"mean_ms\":%.12e,\"stddev_ms\":%.12e,\"min_ms\":%.12e,\"max_ms\":%.12e,"
           "\"n_calls\":%lu,\"n_steps\":%lu,\"converged\":1.0,\"peak_rss_kib\":%ld,"
           "\"check_final_state\":[",
           j->case_id, j->op, GSL_VERSION, j->shape, WARMUPS, REPS, sorted[REPS / 2], mean,
           sqrt(sq / REPS), sorted[0], sorted[REPS - 1], calls, steps, ru.ru_maxrss);
    for (size_t i = 0; i < j->dim; i++) printf("%s%.12e", i ? "," : "", check[i]);
    printf("]}\n");
}

int main(int argc, char **argv) {
    const char *which = argc > 1 ? argv[1] : "all";
    gsl_set_error_handler_off();
    job lv = {"ode_lotka_volterra_rk23",
              "gsl_odeiv2_step_rk2 (embedded 2(3)), eps_rel 1e-6, eps_abs 1e-9",
              "Lotka-Volterra, t in [0, 10]", gsl_odeiv2_step_rk2,
              {lotka, NULL, 2, NULL}, 2, 10.0, 1e-3, 1e-9, 1e-6, {10.0, 5.0}};
    job st = {"ode_stiff_linear_implicit_euler",
              "gsl_odeiv2_step_rk1imp (implicit Euler, analytic jac), eps_rel 1e-4, eps_abs 1e-6",
              "y' = -1000 (y - cos t) - sin t, t in [0, 1]", gsl_odeiv2_step_rk1imp,
              {stiff, stiff_jac, 1, NULL}, 1, 1.0, 1e-3, 1e-6, 1e-4, {0.0, 0.0}};
    int ran = 0;
    if (!strcmp(which, "all") || !strcmp(which, "lotka_volterra")) { run(&lv); ran = 1; }
    if (!strcmp(which, "all") || !strcmp(which, "stiff_linear")) { run(&st); ran = 1; }
    if (!ran) { fprintf(stderr, "unknown case %s\n", which); return 2; }
    return 0;
}
