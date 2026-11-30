// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

import os

fn cuda_tests_enabled() bool {
	return os.getenv('VSL_TEST_CUDA') == '1'
}

fn test_bucket_for_size_rounds_to_power_of_two() {
	b0, c0 := bucket_for_size(0)
	assert b0 == 0
	assert c0 == 256

	b1, c1 := bucket_for_size(100)
	assert b1 == 0
	assert c1 == 256

	b2, c2 := bucket_for_size(256)
	assert b2 == 0
	assert c2 == 256

	b3, c3 := bucket_for_size(300)
	assert b3 == 1
	assert c3 == 512

	b4, c4 := bucket_for_size(4096)
	assert b4 == 4
	assert c4 == 4096

	b5, c5 := bucket_for_size(4097)
	assert b5 == 5
	assert c5 == 8192
}

fn test_pool_rejects_destroyed_and_invalid_device() {
	mut pool_neg := new_buffer_pool(-1, PoolConfig{})
	if _ := pool_neg.acquire(256) {
		assert false, 'expected negative device_id to fail'
	}

	mut pool_closed := new_buffer_pool(0, PoolConfig{})
	pool_closed.destroy()
	if _ := pool_closed.acquire(256) {
		assert false, 'expected destroyed pool acquire to fail'
	}

	if !cuda_tests_enabled() {
		return
	}
	mut pool_oob := new_buffer_pool(999, PoolConfig{})
	if _ := pool_oob.acquire(256) {
		assert false, 'expected out-of-range device_id to fail'
	}
}

fn test_pool_reuse_zero_extra_misses_over_20_iterations() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_default_device()!
	defer {
		dev.release() or {}
	}
	mut pool := new_buffer_pool(dev.device_id, PoolConfig{})
	defer {
		pool.destroy()
	}

	for iter in 0 .. 20 {
		mut b := pool.acquire(1024)!
		assert b.capacity_bytes == 1024
		b.release()
		b.release() // idempotent release check
		st := pool.stats()
		assert st.cache_misses == 1, 'expected 1 cache miss at iter ${iter}, got ${st.cache_misses}'
		assert st.reuse_hits == u64(iter), 'expected ${iter} reuse hits, got ${st.reuse_hits}'
		assert st.active_bytes == 0
	}
}

fn test_pool_oversize_bypass_and_eviction_trim_clear() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_default_device()!
	defer {
		dev.release() or {}
	}
	mut pool := new_buffer_pool(dev.device_id, PoolConfig{
		max_cached_bytes:     4096
		max_pool_alloc_bytes: 2048
	})
	defer {
		pool.destroy()
	}

	// Oversize relative to max_pool_alloc_bytes (4096 > 2048): freed immediately on release.
	mut big := pool.acquire(4096)!
	assert big.capacity_bytes == 4096
	big.release()
	st_big := pool.stats()
	assert st_big.evictions == 1
	assert st_big.cached_bytes == 0

	// Acquire 8 x 1024 B concurrently, then release all -> max_cached_bytes=4096 keeps at most 4.
	mut held := []PooledBuffer{}
	for _ in 0 .. 8 {
		held << pool.acquire(1024)!
	}
	assert pool.stats().peak_active_bytes == 8192
	for mut buf in held {
		buf.release()
	}
	st_cap := pool.stats()
	assert st_cap.active_bytes == 0
	assert st_cap.cached_bytes <= 4096
	assert st_cap.evictions >= 5

	// trim(1024) leaves at most 1024 bytes cached.
	freed := pool.trim(1024)
	assert freed > 0
	assert pool.stats().cached_bytes <= 1024

	// clear() empties cache completely.
	pool.clear()
	st_clr := pool.stats()
	assert st_clr.cached_bytes == 0
	assert st_clr.cached_buffers == 0
}

fn test_pinned_and_mapped_host_async_transfer_parity() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_default_device()!
	defer {
		dev.release() or {}
	}

	input := [f64(1.25), -2.5, 3.75, 42.0, -0.125, 99.5, 7.0, 8.5]
	byte_len := u64(input.len) * sizeof(f64)

	mut pinned := new_pinned_host_buffer(byte_len)!
	defer {
		pinned.release() or {}
	}
	mut pinned_out := new_pinned_host_buffer(byte_len)!
	defer {
		pinned_out.release() or {}
	}
	pinned.write_f64(input)!

	mut mapped := new_mapped_host_buffer(byte_len, true)!
	defer {
		mapped.release() or {}
	}
	assert mapped.mapped
	assert !isnil(mapped.device_ptr)
	mapped.write_f64(input)!
	assert mapped.as_f64_slice(input.len)! == input

	mut p := unsafe { dev.pool }
	mut d_a := p.acquire(byte_len)!
	defer {
		d_a.release()
	}
	mut d_b := p.acquire(byte_len)!
	defer {
		d_b.release()
	}

	d_a.upload_async(pinned.ptr, byte_len, dev.stream)!
	d_b.copy_from_device(&d_a, byte_len, dev.stream)!
	d_b.download_async(pinned_out.ptr, byte_len, dev.stream)!
	dev.synchronize()!

	got := pinned_out.as_f64_slice(input.len)!
	assert got == input

	st := dev.pool_stats()
	assert st.h2d_transfers >= 1
	assert st.d2h_transfers >= 1
	assert st.d2d_transfers >= 1

	// Free / release idempotency check.
	pinned.release()!
	pinned.free()
	mapped.release()!
	mapped.free()
}

fn test_residency_buffer_zero_redundant_copies_and_resize() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_default_device()!
	defer {
		dev.release() or {}
	}

	data := [f64(10.0), 20.0, 30.0, 40.0]
	byte_len := u64(data.len) * sizeof(f64)

	mut rb := new_residency_buffer(dev, byte_len, true)!
	defer {
		rb.release() or {}
	}
	assert rb.state == .uninitialized

	rb.set_host_f64(data)!
	assert rb.state == .host_only
	assert rb.to_device_calls == 0

	// First to_device() performs H2D transfer.
	ptr1 := rb.to_device()!
	assert !isnil(ptr1)
	assert rb.state == .synced
	assert rb.to_device_calls == 1
	assert rb.skipped_transfers == 0

	// Second to_device() skips redundant H2D transfer.
	ptr2 := rb.to_device()!
	assert ptr2 == ptr1
	assert rb.to_device_calls == 1
	assert rb.skipped_transfers == 1

	// to_host() while synced skips redundant D2H transfer.
	got1 := rb.to_host_f64()!
	assert got1 == data
	assert rb.to_host_calls == 0
	assert rb.skipped_transfers == 2

	// mark_device_dirty() keeps data on device and triggers D2H on next to_host().
	rb.mark_device_dirty()
	assert rb.state == .device_only
	ptr3 := rb.to_device()!
	assert ptr3 == ptr1
	assert rb.skipped_transfers == 3

	got2 := rb.to_host_f64()!
	assert got2 == data
	assert rb.to_host_calls == 1
	assert rb.state == .synced

	// Resize grow & shrink returns previous device buffer to pool and resets state.
	new_data := [f64(1.0), 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
	rb.resize(u64(new_data.len) * sizeof(f64))!
	assert rb.state == .uninitialized
	assert isnil(rb.dev_buf.ptr)
	rb.set_host_f64(new_data)!
	ptr_resized := rb.to_device()!
	assert !isnil(ptr_resized)
	assert rb.to_host_f64()! == new_data

	rb.resize(16)!
	assert rb.byte_len == 16
	assert rb.state == .uninitialized

	rb.release()!
	rb.release()! // idempotent
	if _ := rb.to_device() {
		assert false, 'expected to_device after release to fail'
	}
}

fn pool_worker(mut pool GpuBufferPool, iters int, size u64, err_ch chan string) {
	for i in 0 .. iters {
		mut buf := pool.acquire(size + u64(i % 4) * 64) or {
			err_ch <- err.msg()
			return
		}
		buf.release()
	}
	err_ch <- ''
}

fn test_pool_concurrent_four_goroutines() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_default_device()!
	defer {
		dev.release() or {}
	}
	mut pool := new_buffer_pool(dev.device_id, PoolConfig{})
	defer {
		pool.destroy()
	}

	err_ch := chan string{cap: 4}
	iters := 25
	mut threads := []thread{}
	for g in 0 .. 4 {
		threads << spawn pool_worker(mut pool, iters, u64(256 * (g + 1)), err_ch)
	}
	threads.wait()
	for _ in 0 .. 4 {
		msg := <-err_ch
		assert msg == '', 'worker failed: ${msg}'
	}
	st := pool.stats()
	assert st.active_bytes == 0
	assert st.active_buffers == 0
	assert st.alloc_calls == u64(4 * iters)
}

fn test_cuda_device_release_cleans_pool_and_stream() ! {
	if !cuda_tests_enabled() {
		return
	}
	mut dev := get_device(0)!
	assert !isnil(dev.pool)
	assert !isnil(dev.stream)
	assert dev.cublas != 0
	assert dev.cudnn != 0

	mut p := unsafe { dev.pool }
	mut b := p.acquire(512)!
	b.release()
	assert dev.pool_stats().cached_bytes >= 512

	dev.clear_pool()
	assert dev.pool_stats().cached_bytes == 0

	dev.release()!
	assert isnil(dev.pool)
	assert isnil(dev.stream)
	assert dev.cublas == 0
	assert dev.cudnn == 0
}
