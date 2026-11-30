#version 450

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0) readonly buffer BufSrc {
	float src[];
};
layout(set = 0, binding = 1) writeonly buffer BufDst {
	float dst[];
};

void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= src.length()) {
		return;
	}
	float x = src[i];
	if (isnan(x)) {
		dst[i] = x;
		return;
	}
	float ax = abs(x);
	if (ax >= 10.0) {
		dst[i] = x > 0.0 ? 1.0 : -1.0;
		return;
	}
	if (ax < 0.05) {
		float x2 = x * x;
		dst[i] = x * (1.0 - x2 * (0.33333334 - x2 * 0.13333334));
		return;
	}
	float e = exp(-2.0 * ax);
	float t = (1.0 - e) / (1.0 + e);
	dst[i] = x < 0.0 ? -t : t;
}
