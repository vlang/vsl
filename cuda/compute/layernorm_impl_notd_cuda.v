// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import vsl.cuda

fn layernorm_cuda_impl_available() bool {
	return false
}

fn layernorm_kernel_ready(dev &cuda.CudaDevice) bool {
	return false
}

// layernorm_device_cuda requires a -d cuda build and always returns an error otherwise.
pub fn layernorm_device_cuda[T](dev &cuda.CudaDevice, x voidptr, gamma voidptr, beta voidptr, y voidptr, rows int, cols int, eps f64) ! {
	return error('layernorm_device_cuda: build with -d cuda')
}
