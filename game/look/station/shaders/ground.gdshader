shader_type spatial;
// The land around the site: quiet layers plus a painted mask (r wet bank, g ash by the fire, a bare earth). Decorative only.
#include "surface.gdshaderinc"
uniform sampler2D mask : repeat_disable, filter_linear;
uniform vec4 mask_rect = vec4(-32.0, -38.0, 64.0, 64.0); // corner x, z and size
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float height_detail(vec2 p, float earth) {
	return texture(noise_tex, p * 0.55).r * mix(0.25, 0.45, earth) + texture(noise_tex, p * 0.17 + 0.3).r * 0.6;
}

void fragment() {
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine = mix(0.5, texture(noise_tex, wp.xz * 0.47).r, 0.75);
	vec2 muv = (wp.xz - mask_rect.xy) / mask_rect.zw;
	vec4 st = texture(mask, muv);
	float edge = (mid - 0.5) * 0.9 + (fine - 0.5) * 0.5;

	float slope = smoothstep(0.84, 0.70, wn.y + (mid - 0.5) * 0.12);
	float earth = clamp(max(smoothstep(0.42, 0.58, st.a + edge * 0.35), slope), 0.0, 1.0);
	vec3 soil = soil_color(big, mid, fine);
	// small embedded stones, only on bare earth, in clusters
	float peb = smoothstep(0.62, 0.68, texture(noise_tex, wp.xz * 1.7).r) * smoothstep(0.50, 0.62, mid);
	soil = mix(soil, lin(vec3(0.55, 0.53, 0.49)), peb * 0.6);
	vec3 col = mix(turf_color(big, mid, fine), soil, earth);

	float wet = smoothstep(0.30, 0.75, st.r + edge * 0.25);
	float ash = smoothstep(0.32, 0.62, st.g + edge * 0.7);
	col = mix(col, lin(vec3(0.17, 0.155, 0.15)) * (0.7 + 0.8 * fine), ash);
	col = mix(col, lin(vec3(0.50, 0.485, 0.47)), ash * smoothstep(0.60, 0.72, fine * 0.6 + mid * 0.4) * 0.75);
	col *= mix(1.0, 0.45, wet);

	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.24, wet);
	SPECULAR = mix(0.25, 0.5, wet);

	float amp = (1.0 - smoothstep(18.0, 40.0, length(VERTEX))) * mix(0.55, 0.12, wet) * mix(1.0, 1.5, ash);
	const float e = 0.05;
	float h0 = height_detail(wp.xz, earth);
	float hx = height_detail(wp.xz + vec2(e, 0.0), earth) - h0;
	float hz = height_detail(wp.xz + vec2(0.0, e), earth) - h0;
	vec3 n = normalize(wn + vec3(-hx, 0.0, -hz) * amp * 2.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
