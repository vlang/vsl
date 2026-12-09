#version 450
layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

layout(std430, binding = 0) readonly buffer BufIn { float in_data[]; };
layout(std430, binding = 1) buffer BufOut { float out_data[]; };
layout(std430, binding = 2) readonly buffer BufParams { uint params_data[]; };
layout(std430, binding = 3) buffer BufScratch { float scratch_data[]; };

shared float smean[256];
shared float svar[256];

void main() {
	uint n = params_data[0];
	float eps = uintBitsToFloat(params_data[1]);
	uint lid = gl_LocalInvocationID.x;
	if (n == 0u) {
		return;
	}

	// Phase 1: global mean across all elements via strided loop
	float local_sum = 0.0;
	for (uint i = lid; i < n; i += 256u) {
		local_sum += in_data[i];
	}
	smean[lid] = local_sum;
	barrier();
	for (uint s = 128u; s > 0u; s >>= 1u) {
		if (lid < s) {
			smean[lid] += smean[lid + s];
		}
		barrier();
	}
	float mean = smean[0] / float(n);

	// Phase 2: global variance
	float local_var = 0.0;
	for (uint i = lid; i < n; i += 256u) {
		float diff = in_data[i] - mean;
		local_var += diff * diff;
	}
	svar[lid] = local_var;
	barrier();
	for (uint s = 128u; s > 0u; s >>= 1u) {
		if (lid < s) {
			svar[lid] += svar[lid + s];
		}
		barrier();
	}
	float variance = svar[0] / float(n);
	float inv_std = inversesqrt(variance + eps);

	// Phase 3: normalize
	for (uint i = lid; i < n; i += 256u) {
		out_data[i] = (in_data[i] - mean) * inv_std;
	}
}
