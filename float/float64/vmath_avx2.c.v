module float64

#flag @VMODROOT/float/float64/vmath_avx2.c

fn C.vsl_f64v_available() int
fn C.vsl_f64v_exp_dispatch(n int, dst &f64, x &f64) int
fn C.vsl_f64v_expm1_dispatch(n int, dst &f64, x &f64) int
fn C.vsl_f64v_log_dispatch(n int, dst &f64, x &f64) int
fn C.vsl_f64v_log1p_dispatch(n int, dst &f64, x &f64) int
fn C.vsl_f64v_tanh_dispatch(n int, dst &f64, x &f64) int
fn C.vsl_f64v_sigmoid_dispatch(n int, dst &f64, x &f64) int
