shader_type spatial;
// Opaque on purpose: transparent surfaces do not receive screen-space reflections.
// COLOR.r = water depth in metres (baked), UV = metres across and along the stream.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float waves(vec2 p, float t) {
	return textureLod(noise_tex, vec2(p.x * 0.17, p.y * 0.075 - t * 0.040), 1.0).r * 0.72
		+ textureLod(noise_tex, vec2(p.x * 0.42 + 0.3, p.y * 0.21 - t * 0.095), 1.5).r * 0.28;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float d = max(COLOR.r, 0.0);
	const float e = 0.12;
	float h0 = waves(UV, TIME);
	float hx = waves(UV + vec2(e, 0.0), TIME) - h0;
	float hy = waves(UV + vec2(0.0, e), TIME) - h0;
	float calm = 1.0 - smoothstep(10.0, 45.0, length(VERTEX));
	vec3 n = normalize(vec3(-hx * 0.9 * calm, 1.0, -hy * 0.9 * calm));
	float bed = texture(noise_tex, wp.xz * 0.6 + n.xz * 0.1).r;
	vec3 shallow = lin(vec3(0.36, 0.33, 0.255)) * (0.75 + 0.45 * bed);
	vec3 deep = lin(vec3(0.115, 0.185, 0.185));
	vec3 c = mix(shallow, deep, 1.0 - exp(-d * 5.5));
	float lace = texture(noise_tex, vec2(UV.x * 0.9, UV.y * 0.55 - TIME * 0.10)).r;
	float foam = smoothstep(0.10, 0.0, d + (lace - 0.5) * 0.16) * smoothstep(0.48, 0.60, lace);
	// thin current lines in midstream
	float line = smoothstep(0.66, 0.74, texture(noise_tex, vec2(UV.x * 0.55, UV.y * 0.045 - TIME * 0.03)).r);
	foam = max(foam, line * 0.16);
	ALBEDO = mix(c, vec3(0.62, 0.66, 0.67), foam * 0.7);
	ROUGHNESS = mix(0.07, 0.6, foam);
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
