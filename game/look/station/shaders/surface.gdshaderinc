// Shared surface helpers and the ground palette, so the land, the far hills and the editable site are painted from one box.
#include "color.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

float tri_noise(vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(noise_tex, p.zy * s).r * w.x + texture(noise_tex, p.xz * s).r * w.y + texture(noise_tex, p.xy * s).r * w.z;
}

// big and mid are two slow noises: patches of live and dry grass.
vec3 turf_color(float big, float mid, float fine) {
	vec3 live = lin(vec3(0.415, 0.445, 0.30));
	vec3 dry = lin(vec3(0.605, 0.545, 0.385));
	return mix(live, dry, smoothstep(0.36, 0.60, big * 0.65 + mid * 0.35)) * (0.86 + 0.28 * fine);
}

vec3 soil_color(float big, float mid, float fine) {
	vec3 c = mix(lin(vec3(0.45, 0.385, 0.325)), lin(vec3(0.57, 0.495, 0.415)), smoothstep(0.25, 0.8, big * 0.45 + mid * 0.35 + fine * 0.2));
	return c;
}
