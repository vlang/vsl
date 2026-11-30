// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

// ResidencyState describes where valid data currently lives for a ResidencyBuffer.
pub enum ResidencyState {
	uninitialized
	host_only
	device_only
	synced
}

// ResidencyBuffer manages explicit host/device residency and transfer-on-demand storage.
@[heap]
pub struct ResidencyBuffer {
pub:
	dev &CudaDevice = unsafe { nil }
pub mut:
	host_bytes        []u8
	pinned            &PinnedHostBuffer = unsafe { nil }
	dev_buf           PooledBuffer
	byte_len          u64
	state             ResidencyState = .uninitialized
	use_pinned        bool
	released          bool
	to_device_calls   u64
	to_host_calls     u64
	skipped_transfers u64
}

// new_residency_buffer allocates a host/device residency container backed by `dev.pool`.
pub fn new_residency_buffer(dev &CudaDevice, byte_len u64, use_pinned bool) !&ResidencyBuffer {
	if isnil(dev) {
		return error('new_residency_buffer: CudaDevice must not be nil')
	}
	if isnil(dev.pool) {
		return error('new_residency_buffer: device pool is not initialized')
	}
	mut pinned := unsafe { &PinnedHostBuffer(nil) }
	mut host_bytes := []u8{}
	if byte_len > 0 {
		if use_pinned {
			pinned = new_pinned_host_buffer(byte_len)!
		} else {
			host_bytes = []u8{len: int(byte_len)}
		}
	}
	return &ResidencyBuffer{
		dev:        dev
		host_bytes: host_bytes
		pinned:     pinned
		byte_len:   byte_len
		use_pinned: use_pinned
	}
}

// set_host_bytes stages `data` on the host and marks residency as host_only without GPU copy.
pub fn (mut r ResidencyBuffer) set_host_bytes(data []u8) ! {
	if r.released {
		return error('ResidencyBuffer.set_host_bytes: buffer has been released')
	}
	if u64(data.len) != r.byte_len {
		return error('ResidencyBuffer.set_host_bytes: expected ${r.byte_len} bytes, got ${data.len}')
	}
	if r.byte_len > 0 {
		if r.use_pinned && !isnil(r.pinned) {
			r.pinned.write_bytes(data)!
		} else {
			if r.host_bytes.len != data.len {
				r.host_bytes = []u8{len: data.len}
			}
			unsafe {
				C.memcpy(r.host_bytes.data, data.data, data.len)
			}
		}
	}
	r.state = .host_only
}

// set_host_f64 stages an f64 slice on the host and marks residency as host_only.
pub fn (mut r ResidencyBuffer) set_host_f64(data []f64) ! {
	if r.released {
		return error('ResidencyBuffer.set_host_f64: buffer has been released')
	}
	expected := u64(data.len) * sizeof(f64)
	if expected != r.byte_len {
		return error('ResidencyBuffer.set_host_f64: expected ${r.byte_len} bytes, got ${expected}')
	}
	if r.byte_len > 0 {
		if r.use_pinned && !isnil(r.pinned) {
			r.pinned.write_f64(data)!
		} else {
			if r.host_bytes.len != int(expected) {
				r.host_bytes = []u8{len: int(expected)}
			}
			unsafe {
				C.memcpy(r.host_bytes.data, data.data, int(expected))
			}
		}
	}
	r.state = .host_only
}

// to_device ensures valid data resides on the GPU, skipping redundant copies when already resident.
pub fn (mut r ResidencyBuffer) to_device() !voidptr {
	if r.released {
		return error('ResidencyBuffer.to_device: buffer has been released')
	}
	if isnil(r.dev) || isnil(r.dev.pool) {
		return error('ResidencyBuffer.to_device: device pool is not initialized')
	}
	if r.state in [.device_only, .synced] && !isnil(r.dev_buf.ptr) && !r.dev_buf.released {
		r.skipped_transfers++
		return r.dev_buf.ptr
	}
	if r.byte_len == 0 {
		r.skipped_transfers++
		return unsafe { nil }
	}
	if isnil(r.dev_buf.ptr) || r.dev_buf.released {
		mut p := unsafe { r.dev.pool }
		r.dev_buf = p.acquire(r.byte_len)!
	}
	if r.state == .host_only {
		if r.use_pinned && !isnil(r.pinned) && !isnil(r.dev.stream) {
			r.dev_buf.upload_async(r.pinned.ptr, r.byte_len, r.dev.stream)!
			r.dev.synchronize()!
		} else {
			r.dev_buf.upload_sync(r.host_bytes.data, r.byte_len)!
		}
		r.to_device_calls++
		r.state = .synced
	} else {
		r.state = .device_only
	}
	return r.dev_buf.ptr
}

// mark_device_dirty records an in-place GPU write so the next to_host() refreshes host memory.
pub fn (mut r ResidencyBuffer) mark_device_dirty() {
	if !r.released && !isnil(r.dev_buf.ptr) && !r.dev_buf.released {
		r.state = .device_only
	}
}

// to_host ensures valid data is available on the host, skipping redundant D2H copies when current.
pub fn (mut r ResidencyBuffer) to_host() ![]u8 {
	if r.released {
		return error('ResidencyBuffer.to_host: buffer has been released')
	}
	if r.state in [.host_only, .synced] {
		r.skipped_transfers++
		if r.byte_len == 0 {
			return []u8{}
		}
		if r.use_pinned && !isnil(r.pinned) {
			mut out := []u8{len: int(r.byte_len)}
			r.pinned.read_bytes(mut out)!
			return out
		}
		return r.host_bytes.clone()
	}
	if r.state == .uninitialized {
		return error('ResidencyBuffer.to_host: buffer is uninitialized')
	}
	if r.byte_len == 0 {
		r.state = .synced
		return []u8{}
	}
	if isnil(r.dev_buf.ptr) || r.dev_buf.released {
		return error('ResidencyBuffer.to_host: device buffer is unavailable')
	}
	if r.use_pinned && !isnil(r.pinned) && !isnil(r.dev.stream) {
		r.dev_buf.download_async(r.pinned.ptr, r.byte_len, r.dev.stream)!
		r.dev.synchronize()!
		r.to_host_calls++
		r.state = .synced
		mut out := []u8{len: int(r.byte_len)}
		r.pinned.read_bytes(mut out)!
		return out
	}
	if r.host_bytes.len != int(r.byte_len) {
		r.host_bytes = []u8{len: int(r.byte_len)}
	}
	r.dev_buf.download_sync(r.host_bytes.data, r.byte_len)!
	r.to_host_calls++
	r.state = .synced
	return r.host_bytes.clone()
}

// to_host_f64 returns the resident contents copied into a fresh []f64 slice.
pub fn (mut r ResidencyBuffer) to_host_f64() ![]f64 {
	raw := r.to_host()!
	elem_size := int(sizeof(f64))
	if raw.len % elem_size != 0 {
		return error('ResidencyBuffer.to_host_f64: byte length ${raw.len} is not a multiple of ${elem_size}')
	}
	count := raw.len / elem_size
	mut out := []f64{len: count}
	if count > 0 {
		unsafe {
			C.memcpy(out.data, raw.data, raw.len)
		}
	}
	return out
}

// resize releases any leased device buffer back to the pool and resizes host backing storage.
pub fn (mut r ResidencyBuffer) resize(new_byte_len u64) ! {
	if r.released {
		return error('ResidencyBuffer.resize: buffer has been released')
	}
	r.dev_buf.release()
	if !isnil(r.pinned) {
		r.pinned.release()!
		r.pinned = unsafe { nil }
	}
	if new_byte_len == 0 {
		r.host_bytes = []u8{}
	} else if r.use_pinned {
		r.pinned = new_pinned_host_buffer(new_byte_len)!
		r.host_bytes = []u8{}
	} else {
		r.host_bytes = []u8{len: int(new_byte_len)}
	}
	r.byte_len = new_byte_len
	r.state = .uninitialized
}

// release returns the device buffer to the pool and frees pinned host storage; idempotent.
pub fn (mut r ResidencyBuffer) release() ! {
	if r.released {
		return
	}
	r.dev_buf.release()
	if !isnil(r.pinned) {
		r.pinned.release()!
		r.pinned = unsafe { nil }
	}
	r.host_bytes = []u8{}
	r.byte_len = 0
	r.state = .uninitialized
	r.released = true
}
