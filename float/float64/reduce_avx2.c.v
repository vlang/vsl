module float64

#flag @VMODROOT/float/float64/reduce_avx2.c

fn C.vsl_f64r_available() int
fn C.vsl_f64r_minmax_dispatch(n i64, x &f64, out &f64) int
fn C.vsl_f64r_min_dispatch(n i64, x &f64, out &f64) int
fn C.vsl_f64r_max_dispatch(n i64, x &f64, out &f64) int
fn C.vsl_f64r_arg_dispatch(n i64, x &f64, is_max int, out &i64) int
fn C.vsl_f64r_sum_dispatch(n i64, x &f64, out &f64) int
