// Copyright (c) 2024-2026 VSL Contributors
// SPDX-License-Identifier: MIT
module cuda

// PinnedHostBuffer manages page-locked (and optionally device-mapped) host memory.
@[heap]
pub struct PinnedHostBuffer {
pub mut:
	ptr        voidptr
	device_ptr voidptr
	bytes      u64
	flags      u32
	mapped     bool
	freed      bool
}

// new_pinned_host_buffer allocates `bytes` of page-locked host memory via cudaMallocHost.
pub fn new_pinned_host_buffer(bytes u64) !&PinnedHostBuffer {
	if bytes == 0 {
		return &PinnedHostBuffer{
			bytes: 0
			flags: cuda_host_alloc_default
		}
	}
	mut ptr := unsafe { nil }
	status := C.cudaMallocHost(&ptr, bytes)
	if status != 0 {
		return error('new_pinned_host_buffer: cudaMallocHost(${bytes}) failed: ${cuda_error(status)}')
	}
	return &PinnedHostBuffer{
		ptr:   ptr
		bytes: bytes
		flags: cuda_host_alloc_default
	}
}

// new_mapped_host_buffer allocates device-mapped page-locked host memory for zero-copy access.
pub fn new_mapped_host_buffer(bytes u64, portable bool) !&PinnedHostBuffer {
	flags := cuda_host_alloc_mapped | if portable {
		cuda_host_alloc_portable
	} else {
		u32(0)
	}
	if bytes == 0 {
		return &PinnedHostBuffer{
			bytes:  0
			flags:  flags
			mapped: true
		}
	}
	mut ptr := unsafe { nil }
	status := C.cudaHostAlloc(&ptr, bytes, flags)
	if status != 0 {
		return error('new_mapped_host_buffer: cudaHostAlloc(${bytes}) failed: ${cuda_error(status)}')
	}
	mut dev_ptr := unsafe { nil }
	ptr_status := C.cudaHostGetDevicePointer(&dev_ptr, ptr, 0)
	if ptr_status != 0 {
		C.cudaFreeHost(ptr)
		return error('new_mapped_host_buffer: cudaHostGetDevicePointer failed: ${cuda_error(ptr_status)}')
	}
	return &PinnedHostBuffer{
		ptr:        ptr
		device_ptr: dev_ptr
		bytes:      bytes
		flags:      flags
		mapped:     true
	}
}

// write_bytes copies `src` bytes into the pinned host buffer.
pub fn (b &PinnedHostBuffer) write_bytes(src []u8) ! {
	if b.freed {
		return error('PinnedHostBuffer.write_bytes: buffer has been freed')
	}
	if u64(src.len) > b.bytes {
		return error('PinnedHostBuffer.write_bytes: ${src.len} bytes exceeds capacity ${b.bytes}')
	}
	if src.len == 0 {
		return
	}
	if isnil(b.ptr) {
		return error('PinnedHostBuffer.write_bytes: buffer pointer is nil')
	}
	unsafe {
		C.memcpy(b.ptr, src.data, src.len)
	}
}

// read_bytes copies `dst.len` bytes from the pinned host buffer into `dst`.
pub fn (b &PinnedHostBuffer) read_bytes(mut dst []u8) ! {
	if b.freed {
		return error('PinnedHostBuffer.read_bytes: buffer has been freed')
	}
	if u64(dst.len) > b.bytes {
		return error('PinnedHostBuffer.read_bytes: ${dst.len} bytes exceeds capacity ${b.bytes}')
	}
	if dst.len == 0 {
		return
	}
	if isnil(b.ptr) {
		return error('PinnedHostBuffer.read_bytes: buffer pointer is nil')
	}
	unsafe {
		C.memcpy(dst.data, b.ptr, dst.len)
	}
}

// write_f64 copies an f64 slice into the pinned host buffer.
pub fn (b &PinnedHostBuffer) write_f64(src []f64) ! {
	if b.freed {
		return error('PinnedHostBuffer.write_f64: buffer has been freed')
	}
	byte_len := u64(src.len) * sizeof(f64)
	if byte_len > b.bytes {
		return error('PinnedHostBuffer.write_f64: ${byte_len} bytes exceeds capacity ${b.bytes}')
	}
	if src.len == 0 {
		return
	}
	if isnil(b.ptr) {
		return error('PinnedHostBuffer.write_f64: buffer pointer is nil')
	}
	unsafe {
		C.memcpy(b.ptr, src.data, int(byte_len))
	}
}

// read_f64 copies `dst.len` f64 elements from the pinned host buffer into `dst`.
pub fn (b &PinnedHostBuffer) read_f64(mut dst []f64) ! {
	if b.freed {
		return error('PinnedHostBuffer.read_f64: buffer has been freed')
	}
	byte_len := u64(dst.len) * sizeof(f64)
	if byte_len > b.bytes {
		return error('PinnedHostBuffer.read_f64: ${byte_len} bytes exceeds capacity ${b.bytes}')
	}
	if dst.len == 0 {
		return
	}
	if isnil(b.ptr) {
		return error('PinnedHostBuffer.read_f64: buffer pointer is nil')
	}
	unsafe {
		C.memcpy(dst.data, b.ptr, int(byte_len))
	}
}

// as_f64_slice returns a new []f64 populated with `count` elements from the pinned host buffer.
pub fn (b &PinnedHostBuffer) as_f64_slice(count int) ![]f64 {
	if count < 0 {
		return error('PinnedHostBuffer.as_f64_slice: negative count ${count}')
	}
	mut out := []f64{len: count}
	b.read_f64(mut out)!
	return out
}

// release frees the page-locked host allocation and returns any CUDA error; repeated calls are safe.
pub fn (mut b PinnedHostBuffer) release() ! {
	if b.freed {
		return
	}
	if !isnil(b.ptr) {
		status := C.cudaFreeHost(b.ptr)
		if status != 0 {
			return error('PinnedHostBuffer.release: cudaFreeHost failed: ${cuda_error(status)}')
		}
	}
	b.ptr = unsafe { nil }
	b.device_ptr = unsafe { nil }
	b.freed = true
}

// free releases the page-locked host allocation; repeated calls are safe.
pub fn (mut b PinnedHostBuffer) free() {
	b.release() or {}
}
