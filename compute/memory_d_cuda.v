// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

import vsl.cuda

fn resolve_attached_cuda_device(ctx &ComputeContext) !&cuda.CudaDevice {
	if ctx.select_backend() != .cuda {
		return error('compute: context backend is not .cuda')
	}
	if isnil(ctx.cuda_device) {
		return error('compute: no CUDA device attached to ComputeContext')
	}
	return unsafe { &cuda.CudaDevice(ctx.cuda_device) }
}

// cuda_pool_stats returns buffer pool telemetry for the CUDA device attached to ctx.
pub fn cuda_pool_stats(ctx &ComputeContext) !CudaPoolStats {
	dev := resolve_attached_cuda_device(ctx)!
	st := dev.pool_stats()
	return CudaPoolStats{
		alloc_calls:       st.alloc_calls
		reuse_hits:        st.reuse_hits
		cache_misses:      st.cache_misses
		evictions:         st.evictions
		h2d_transfers:     st.h2d_transfers
		d2h_transfers:     st.d2h_transfers
		d2d_transfers:     st.d2d_transfers
		h2d_bytes:         st.h2d_bytes
		d2h_bytes:         st.d2h_bytes
		active_bytes:      st.active_bytes
		cached_bytes:      st.cached_bytes
		peak_active_bytes: st.peak_active_bytes
		peak_total_bytes:  st.peak_total_bytes
		active_buffers:    st.active_buffers
		cached_buffers:    st.cached_buffers
	}
}

// cuda_trim_pool evicts cached GPU buffers down to target_bytes on the attached CUDA device.
pub fn cuda_trim_pool(ctx &ComputeContext, target_bytes u64) !int {
	dev := resolve_attached_cuda_device(ctx)!
	return dev.trim_pool(target_bytes)
}

// cuda_clear_pool frees all cached GPU buffers on the attached CUDA device.
pub fn cuda_clear_pool(ctx &ComputeContext) ! {
	dev := resolve_attached_cuda_device(ctx)!
	dev.clear_pool()
}
