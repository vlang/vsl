#version 450
layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

layout(std430, binding = 0) readonly buffer BufIn { float in_data[]; };
layout(std430, binding = 1) buffer BufOut { float out_data[]; };
layout(std430, binding = 2) readonly buffer BufParams { uint params_data[]; };
layout(std430, binding = 3) buffer BufScratch { float scratch_data[]; };

shared float smax[256];
shared float ssum[256];

void main() {
	uint n = params_data[0];
	uint lid = gl_LocalInvocationID.x;
	if (n == 0u) {
		return;
	}

	// Phase 1: global maximum across all elements via strided loop
	float local_max = -3.402823466e+38;
	for (uint i = lid; i < n; i += 256u) {
		local_max = max(local_max, in_data[i]);
	}
	smax[lid] = local_max;
	barrier();
	for (uint s = 128u; s > 0u; s >>= 1u) {
		if (lid < s) {
			smax[lid] = max(smax[lid], smax[lid + s]);
		}
		barrier();
	}
	float global_max = smax[0];

	// Phase 2: shifted exponentials and global sum
	float local_sum = 0.0;
	for (uint i = lid; i < n; i += 256u) {
		float e = exp(in_data[i] - global_max);
		out_data[i] = e;
		local_sum += e;
	}
	ssum[lid] = local_sum;
	barrier();
	for (uint s = 128u; s > 0u; s >>= 1u) {
		if (lid < s) {
			ssum[lid] += ssum[lid + s];
		}
		barrier();
	}
	float global_sum = ssum[0];

	// Phase 3: normalize
	if (global_sum > 0.0) {
		for (uint i = lid; i < n; i += 256u) {
			out_data[i] = out_data[i] / global_sum;
		}
	}
}
