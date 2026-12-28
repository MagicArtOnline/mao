shader_type spatial;
// Ground: quiet layers plus a state mask (r wet, g burnt, b frost, a bare earth).
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D state_mask : repeat_disable, filter_linear;
uniform float mask_size = 64.0;
global uniform vec4 dig;
varying vec3 wp;
varying vec3 wn;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float height_detail(vec2 p, float earth) {
	float f = texture(noise_tex, p * 0.55).r;
	float g = texture(noise_tex, p * 0.17 + 0.3).r;
	return f * mix(0.25, 0.45, earth) + g * 0.6;
}

void fragment() {
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine = mix(0.5, texture(noise_tex, wp.xz * 0.47).r, 0.75);
	vec4 st = vec4(0.0);
	vec2 muv = wp.xz / mask_size + 0.5;
	if (all(greaterThan(muv, vec2(0.0))) && all(lessThan(muv, vec2(1.0)))) st = texture(state_mask, muv);
	float edge = (mid - 0.5) * 0.9 + (fine - 0.5) * 0.5;

	float in_dig = dig.z > 0.0 ? smoothstep(dig.z * 1.12, dig.z * 0.98, length(wp.xz - dig.xy) + edge * 0.18) : 0.0;
	float slope = smoothstep(0.84, 0.70, wn.y + (mid - 0.5) * 0.12);
	float earth = clamp(max(smoothstep(0.42, 0.58, st.a + edge * 0.35), slope), 0.0, 1.0);
	earth = max(earth, in_dig);

	vec3 live = lin(vec3(0.36, 0.40, 0.235));
	vec3 dry = lin(vec3(0.60, 0.515, 0.32));
	vec3 grass = mix(live, dry, smoothstep(0.36, 0.60, big * 0.65 + mid * 0.35)) * (0.86 + 0.28 * fine);
	vec3 soil = mix(lin(vec3(0.385, 0.30, 0.235)), lin(vec3(0.50, 0.405, 0.32)), smoothstep(0.25, 0.8, big * 0.45 + mid * 0.35 + fine * 0.2));
	// small embedded stones, only on bare earth, in clusters
	float peb = smoothstep(0.62, 0.68, texture(noise_tex, wp.xz * 1.7).r) * smoothstep(0.50, 0.62, mid);
	soil = mix(soil, lin(vec3(0.55, 0.53, 0.49)), peb * 0.6);
	vec3 col = mix(grass, soil, earth);
	// a fresh cut is darker and damper, with one paler clay band
	vec3 cut = mix(lin(vec3(0.27, 0.20, 0.155)), lin(vec3(0.50, 0.38, 0.27)), smoothstep(0.12, 0.0, abs(wp.y + 0.55 + (mid - 0.5) * 0.3)));
	col = mix(col, cut * (0.8 + 0.4 * fine), in_dig * 0.9);

	float wet = smoothstep(0.30, 0.75, st.r + edge * 0.25);
	float burn = smoothstep(0.32, 0.62, st.g + edge * 0.7);
	float frost = smoothstep(0.34, 0.66, st.b + edge * 0.9) * smoothstep(0.55, 0.85, wn.y);
	col = mix(col, lin(vec3(0.13, 0.12, 0.115)) * (0.7 + 0.8 * fine), burn);
	// pale ash flecks
	col = mix(col, lin(vec3(0.50, 0.485, 0.47)), burn * smoothstep(0.60, 0.72, fine * 0.6 + mid * 0.4) * 0.75);
	col *= mix(1.0, 0.42, wet);
	float crystal = smoothstep(0.35, 0.62, fine + (mid - 0.5) * 0.4);
	col = mix(col, lin(vec3(0.70, 0.755, 0.78)), frost * mix(0.30, 0.90, crystal));

	float rough = mix(0.96, 0.24, wet);
	rough = mix(rough, 0.62, frost);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.25, 0.5, max(wet, frost));

	float dist = length(VERTEX);
	float amp = (1.0 - smoothstep(18.0, 40.0, dist)) * mix(0.55, 0.12, wet) * mix(1.0, 1.5, burn);
	const float e = 0.05;
	float h0 = height_detail(wp.xz, earth);
	float hx = height_detail(wp.xz + vec2(e, 0.0), earth) - h0;
	float hz = height_detail(wp.xz + vec2(0.0, e), earth) - h0;
	vec3 n = normalize(wn + vec3(-hx, 0.0, -hz) * amp * 2.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
