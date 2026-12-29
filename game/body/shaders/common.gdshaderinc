// A colour written in the shader as sRGB, in the space this renderer lights in: Forward+ lights linear values, Compatibility
// stored ones. Uniforms marked source_color have already been brought there.
vec3 lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

// A factor that darkens or tints a colour, written for linear light, in the space this renderer lights in.
vec3 tint(vec3 share) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(max(share, vec3(0.0)), vec3(1.0 / 2.2));
#else
	return share;
#endif
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Bends a normal by the slope of a height in metres, without tangents. The slopes are given per screen pixel, across and down.
vec3 bump_by(vec3 normal, vec3 vertex, float across, float down) {
	vec3 dx = dFdx(vertex), dy = dFdy(vertex);
	vec3 r1 = cross(dy, normal), r2 = cross(normal, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (across * r1 + down * r2);
	return normalize(max(abs(det), 1e-9) * normal - grad);
}

vec3 bump(vec3 normal, vec3 vertex, float height) { return bump_by(normal, vertex, dFdx(height), dFdy(height)); }
