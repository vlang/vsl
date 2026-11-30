// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module compute

// CudaPoolStats summarizes allocation, reuse, and transfer counters for a CUDA ComputeContext.
pub struct CudaPoolStats {
pub:
	alloc_calls       u64
	reuse_hits        u64
	cache_misses      u64
	evictions         u64
	h2d_transfers     u64
	d2h_transfers     u64
	d2d_transfers     u64
	h2d_bytes         u64
	d2h_bytes         u64
	active_bytes      u64
	cached_bytes      u64
	peak_active_bytes u64
	peak_total_bytes  u64
	active_buffers    int
	cached_buffers    int
}
