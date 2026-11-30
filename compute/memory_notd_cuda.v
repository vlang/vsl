// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

// cuda_pool_stats returns buffer pool telemetry for the CUDA device attached to ctx.
pub fn cuda_pool_stats(ctx &ComputeContext) !CudaPoolStats {
	_ = ctx
	return error('compute.cuda_pool_stats: build with -d cuda')
}

// cuda_trim_pool evicts cached GPU buffers down to target_bytes on the attached CUDA device.
pub fn cuda_trim_pool(ctx &ComputeContext, target_bytes u64) !int {
	_ = ctx
	_ = target_bytes
	return error('compute.cuda_trim_pool: build with -d cuda')
}

// cuda_clear_pool frees all cached GPU buffers on the attached CUDA device.
pub fn cuda_clear_pool(ctx &ComputeContext) ! {
	_ = ctx
	return error('compute.cuda_clear_pool: build with -d cuda')
}
