module float32

#flag @VMODROOT/float/float32/reduce_avx2.c

fn C.vsl_f32r_available() int
fn C.vsl_f32r_minmax_dispatch(n i64, x &f32, out &f32) int
fn C.vsl_f32r_min_dispatch(n i64, x &f32, out &f32) int
fn C.vsl_f32r_max_dispatch(n i64, x &f32, out &f32) int
fn C.vsl_f32r_arg_dispatch(n i64, x &f32, is_max int, out &i64) int
fn C.vsl_f32r_sum_dispatch(n i64, x &f32, out &f32) int
