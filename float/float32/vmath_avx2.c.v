module float32

#flag @VMODROOT/float/float32/vmath_avx2.c

fn C.vsl_f32v_available() int
fn C.vsl_f32v_exp_dispatch(n int, dst &f32, x &f32) int
fn C.vsl_f32v_expm1_dispatch(n int, dst &f32, x &f32) int
fn C.vsl_f32v_log_dispatch(n int, dst &f32, x &f32) int
fn C.vsl_f32v_log1p_dispatch(n int, dst &f32, x &f32) int
fn C.vsl_f32v_tanh_dispatch(n int, dst &f32, x &f32) int
fn C.vsl_f32v_sigmoid_dispatch(n int, dst &f32, x &f32) int
