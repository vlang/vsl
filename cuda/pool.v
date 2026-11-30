// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

import sync

// min_bucket_bytes is the smallest allocation bucket in bytes (256 B).
pub const min_bucket_bytes = u64(256)

// max_bucket_count is the number of power-of-2 buckets (256 B .. 128 TiB).
const max_bucket_count = 40

// default_max_cached_bytes is the default pool cache cap (512 MiB).
pub const default_max_cached_bytes = u64(512) * 1024 * 1024

// default_max_pool_alloc_bytes is the default max single-buffer size cached on release (256 MiB).
pub const default_max_pool_alloc_bytes = u64(256) * 1024 * 1024

// PoolConfig configures size limits for a GpuBufferPool.
pub struct PoolConfig {
pub:
	max_cached_bytes     u64 = default_max_cached_bytes
	max_pool_alloc_bytes u64 = default_max_pool_alloc_bytes
}

// PoolStats tracks allocation, reuse, eviction, and transfer telemetry for a GpuBufferPool.
pub struct PoolStats {
pub mut:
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

struct PooledEntry {
	ptr            voidptr
	capacity_bytes u64
	bucket         int
	seq            u64
}

// PooledBuffer represents a device memory buffer leased from a GpuBufferPool.
@[heap]
pub struct PooledBuffer {
pub mut:
	ptr             voidptr
	requested_bytes u64
	capacity_bytes  u64
	bucket          int
	device_id       int
	pool            &GpuBufferPool = unsafe { nil }
	released        bool
}

// GpuBufferPool manages reusable power-of-2 bucketed CUDA device buffers.
@[heap]
pub struct GpuBufferPool {
pub mut:
	device_id            int
	max_cached_bytes     u64
	max_pool_alloc_bytes u64
	closed               bool
mut:
	buckets  [40][]PooledEntry
	stats    PoolStats
	next_seq u64
	mu       sync.Mutex
}

// bucket_for_size computes the power-of-2 bucket index and capacity in bytes for a request.
pub fn bucket_for_size(bytes u64) (int, u64) {
	if bytes <= min_bucket_bytes {
		return 0, min_bucket_bytes
	}
	mut cap := min_bucket_bytes
	mut idx := 0
	for cap < bytes && idx + 1 < max_bucket_count {
		cap <<= 1
		idx++
	}
	return idx, cap
}

// new_buffer_pool creates a thread-safe GpuBufferPool for the given CUDA device.
pub fn new_buffer_pool(device_id int, cfg PoolConfig) &GpuBufferPool {
	return &GpuBufferPool{
		device_id:            device_id
		max_cached_bytes:     cfg.max_cached_bytes
		max_pool_alloc_bytes: cfg.max_pool_alloc_bytes
	}
}

// acquire returns a device buffer of at least `bytes` capacity, reusing a cached block when available.
pub fn (mut p GpuBufferPool) acquire(bytes u64) !PooledBuffer {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	if p.closed {
		return error('GpuBufferPool.acquire: pool is destroyed')
	}
	if p.device_id < 0 {
		return error('GpuBufferPool.acquire: invalid device_id ${p.device_id}')
	}
	mut cur_dev := -1
	if C.cudaGetDevice(&cur_dev) != 0 || cur_dev != p.device_id {
		set_status := C.cudaSetDevice(p.device_id)
		if set_status != 0 {
			return error('GpuBufferPool.acquire: cudaSetDevice(${p.device_id}) failed: ${cuda_error(set_status)}')
		}
	}

	bucket, cap := bucket_for_size(bytes)
	if cap < bytes {
		return error('GpuBufferPool.acquire: requested size ${bytes} exceeds maximum bucket capacity')
	}

	p.stats.alloc_calls++
	if p.buckets[bucket].len > 0 {
		entry := p.buckets[bucket].pop()
		p.stats.reuse_hits++
		if p.stats.cached_bytes >= entry.capacity_bytes {
			p.stats.cached_bytes -= entry.capacity_bytes
		} else {
			p.stats.cached_bytes = 0
		}
		if p.stats.cached_buffers > 0 {
			p.stats.cached_buffers--
		}
		p.stats.active_bytes += entry.capacity_bytes
		p.stats.active_buffers++
		p.update_peaks_locked()
		return PooledBuffer{
			ptr:             entry.ptr
			requested_bytes: bytes
			capacity_bytes:  entry.capacity_bytes
			bucket:          bucket
			device_id:       p.device_id
			pool:            p
		}
	}

	mut ptr := unsafe { nil }
	mut status := C.cudaMalloc(&ptr, cap)
	if status == cuda_error_memory_allocation {
		p.trim_locked(0)
		status = C.cudaMalloc(&ptr, cap)
	}
	if status != 0 {
		return error('GpuBufferPool.acquire: cudaMalloc(${cap}) failed: ${cuda_error(status)}')
	}

	p.stats.cache_misses++
	p.stats.active_bytes += cap
	p.stats.active_buffers++
	p.update_peaks_locked()
	return PooledBuffer{
		ptr:             ptr
		requested_bytes: bytes
		capacity_bytes:  cap
		bucket:          bucket
		device_id:       p.device_id
		pool:            p
	}
}

// recycle returns a PooledBuffer to the pool cache, or frees it if over capacity or closed.
pub fn (mut p GpuBufferPool) recycle(mut buf PooledBuffer) {
	if buf.released || isnil(buf.ptr) {
		buf.released = true
		buf.ptr = unsafe { nil }
		return
	}
	ptr := buf.ptr
	cap := buf.capacity_bytes
	bucket := buf.bucket
	buf.ptr = unsafe { nil }
	buf.released = true

	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	if p.stats.active_bytes >= cap {
		p.stats.active_bytes -= cap
	} else {
		p.stats.active_bytes = 0
	}
	if p.stats.active_buffers > 0 {
		p.stats.active_buffers--
	}

	if p.closed || cap > p.max_pool_alloc_bytes || cap > p.max_cached_bytes || bucket < 0
		|| bucket >= max_bucket_count {
		C.cudaFree(ptr)
		p.stats.evictions++
		return
	}

	for p.stats.cached_bytes + cap > p.max_cached_bytes {
		if !p.evict_oldest_locked() {
			break
		}
	}
	if p.stats.cached_bytes + cap > p.max_cached_bytes {
		C.cudaFree(ptr)
		p.stats.evictions++
		return
	}

	p.next_seq++
	p.buckets[bucket] << PooledEntry{
		ptr:            ptr
		capacity_bytes: cap
		bucket:         bucket
		seq:            p.next_seq
	}
	p.stats.cached_bytes += cap
	p.stats.cached_buffers++
	p.update_peaks_locked()
}

// trim evicts cached buffers until cached_bytes <= target_cached_bytes and returns the freed count.
pub fn (mut p GpuBufferPool) trim(target_cached_bytes u64) int {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	return p.trim_locked(target_cached_bytes)
}

// clear frees all cached buffers in the pool while keeping active leases intact.
pub fn (mut p GpuBufferPool) clear() {
	p.trim(0)
}

// destroy frees all cached buffers and marks the pool closed so future acquires fail.
pub fn (mut p GpuBufferPool) destroy() {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	p.trim_locked(0)
	p.closed = true
}

// stats returns a thread-safe snapshot of pool allocation and transfer statistics.
pub fn (mut p GpuBufferPool) stats() PoolStats {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	return p.stats
}

// reset_stats zeroes cumulative counters while preserving live active and cached byte gauges.
pub fn (mut p GpuBufferPool) reset_stats() {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	active_b := p.stats.active_bytes
	cached_b := p.stats.cached_bytes
	active_n := p.stats.active_buffers
	cached_n := p.stats.cached_buffers
	p.stats = PoolStats{
		active_bytes:      active_b
		cached_bytes:      cached_b
		peak_active_bytes: active_b
		peak_total_bytes:  active_b + cached_b
		active_buffers:    active_n
		cached_buffers:    cached_n
	}
}

// record_transfer increments transfer counters for the given cudaMemcpyKind and byte count.
pub fn (mut p GpuBufferPool) record_transfer(kind int, bytes u64) {
	p.mu.@lock()
	defer {
		p.mu.unlock()
	}
	match kind {
		cuda_memcpy_host_to_device {
			p.stats.h2d_transfers++
			p.stats.h2d_bytes += bytes
		}
		cuda_memcpy_device_to_host {
			p.stats.d2h_transfers++
			p.stats.d2h_bytes += bytes
		}
		cuda_memcpy_device_to_device {
			p.stats.d2d_transfers++
		}
		else {}
	}
}

fn (mut p GpuBufferPool) update_peaks_locked() {
	if p.stats.active_bytes > p.stats.peak_active_bytes {
		p.stats.peak_active_bytes = p.stats.active_bytes
	}
	total := p.stats.active_bytes + p.stats.cached_bytes
	if total > p.stats.peak_total_bytes {
		p.stats.peak_total_bytes = total
	}
}

fn (mut p GpuBufferPool) evict_oldest_locked() bool {
	mut oldest_bucket := -1
	mut oldest_seq := u64(0)
	for b in 0 .. max_bucket_count {
		if p.buckets[b].len == 0 {
			continue
		}
		seq := p.buckets[b][0].seq
		if oldest_bucket == -1 || seq < oldest_seq {
			oldest_bucket = b
			oldest_seq = seq
		}
	}
	if oldest_bucket < 0 {
		return false
	}
	entry := p.buckets[oldest_bucket][0]
	p.buckets[oldest_bucket].delete(0)
	C.cudaFree(entry.ptr)
	if p.stats.cached_bytes >= entry.capacity_bytes {
		p.stats.cached_bytes -= entry.capacity_bytes
	} else {
		p.stats.cached_bytes = 0
	}
	if p.stats.cached_buffers > 0 {
		p.stats.cached_buffers--
	}
	p.stats.evictions++
	return true
}

fn (mut p GpuBufferPool) trim_locked(target_cached_bytes u64) int {
	mut freed := 0
	for p.stats.cached_bytes > target_cached_bytes {
		if !p.evict_oldest_locked() {
			break
		}
		freed++
	}
	return freed
}

// release returns the buffer to its owning pool (or frees it directly); repeated calls are safe.
pub fn (mut b PooledBuffer) release() {
	if b.released || isnil(b.ptr) {
		b.released = true
		b.ptr = unsafe { nil }
		return
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.recycle(mut b)
		return
	}
	C.cudaFree(b.ptr)
	b.ptr = unsafe { nil }
	b.released = true
}

// upload_sync copies `bytes` from host pointer `data` to the device buffer synchronously.
pub fn (b &PooledBuffer) upload_sync(data voidptr, bytes u64) ! {
	if bytes == 0 {
		return
	}
	if b.released || isnil(b.ptr) {
		return error('PooledBuffer.upload_sync: buffer has been released')
	}
	if isnil(data) {
		return error('PooledBuffer.upload_sync: host pointer is nil')
	}
	if bytes > b.capacity_bytes {
		return error('PooledBuffer.upload_sync: ${bytes} bytes exceeds buffer capacity ${b.capacity_bytes}')
	}
	status := C.cudaMemcpy(b.ptr, data, bytes, cuda_memcpy_host_to_device)
	if status != 0 {
		return error('PooledBuffer.upload_sync: cudaMemcpy H2D failed: ${cuda_error(status)}')
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.record_transfer(cuda_memcpy_host_to_device, bytes)
	}
}

// download_sync copies `bytes` from the device buffer to host pointer `dst` synchronously.
pub fn (b &PooledBuffer) download_sync(dst voidptr, bytes u64) ! {
	if bytes == 0 {
		return
	}
	if b.released || isnil(b.ptr) {
		return error('PooledBuffer.download_sync: buffer has been released')
	}
	if isnil(dst) {
		return error('PooledBuffer.download_sync: host pointer is nil')
	}
	if bytes > b.capacity_bytes {
		return error('PooledBuffer.download_sync: ${bytes} bytes exceeds buffer capacity ${b.capacity_bytes}')
	}
	status := C.cudaMemcpy(dst, b.ptr, bytes, cuda_memcpy_device_to_host)
	if status != 0 {
		return error('PooledBuffer.download_sync: cudaMemcpy D2H failed: ${cuda_error(status)}')
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.record_transfer(cuda_memcpy_device_to_host, bytes)
	}
}

// upload_async enqueues a host-to-device transfer on `stream`.
pub fn (b &PooledBuffer) upload_async(data voidptr, bytes u64, stream CudaStream) ! {
	if bytes == 0 {
		return
	}
	if b.released || isnil(b.ptr) {
		return error('PooledBuffer.upload_async: buffer has been released')
	}
	if isnil(data) {
		return error('PooledBuffer.upload_async: host pointer is nil')
	}
	if bytes > b.capacity_bytes {
		return error('PooledBuffer.upload_async: ${bytes} bytes exceeds buffer capacity ${b.capacity_bytes}')
	}
	status := C.cudaMemcpyAsync(b.ptr, data, bytes, cuda_memcpy_host_to_device, stream)
	if status != 0 {
		return error('PooledBuffer.upload_async: cudaMemcpyAsync H2D failed: ${cuda_error(status)}')
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.record_transfer(cuda_memcpy_host_to_device, bytes)
	}
}

// download_async enqueues a device-to-host transfer on `stream`.
pub fn (b &PooledBuffer) download_async(dst voidptr, bytes u64, stream CudaStream) ! {
	if bytes == 0 {
		return
	}
	if b.released || isnil(b.ptr) {
		return error('PooledBuffer.download_async: buffer has been released')
	}
	if isnil(dst) {
		return error('PooledBuffer.download_async: host pointer is nil')
	}
	if bytes > b.capacity_bytes {
		return error('PooledBuffer.download_async: ${bytes} bytes exceeds buffer capacity ${b.capacity_bytes}')
	}
	status := C.cudaMemcpyAsync(dst, b.ptr, bytes, cuda_memcpy_device_to_host, stream)
	if status != 0 {
		return error('PooledBuffer.download_async: cudaMemcpyAsync D2H failed: ${cuda_error(status)}')
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.record_transfer(cuda_memcpy_device_to_host, bytes)
	}
}

// copy_from_device copies `bytes` from another PooledBuffer on the device.
pub fn (b &PooledBuffer) copy_from_device(src &PooledBuffer, bytes u64, stream CudaStream) ! {
	if bytes == 0 {
		return
	}
	if b.released || isnil(b.ptr) || src.released || isnil(src.ptr) {
		return error('PooledBuffer.copy_from_device: buffer has been released')
	}
	if bytes > b.capacity_bytes || bytes > src.capacity_bytes {
		return error('PooledBuffer.copy_from_device: ${bytes} bytes exceeds buffer capacity')
	}
	status := if !isnil(stream) {
		C.cudaMemcpyAsync(b.ptr, src.ptr, bytes, cuda_memcpy_device_to_device, stream)
	} else {
		C.cudaMemcpy(b.ptr, src.ptr, bytes, cuda_memcpy_device_to_device)
	}
	if status != 0 {
		return error('PooledBuffer.copy_from_device: device copy failed: ${cuda_error(status)}')
	}
	if !isnil(b.pool) {
		mut p := unsafe { b.pool }
		p.record_transfer(cuda_memcpy_device_to_device, bytes)
	}
}
