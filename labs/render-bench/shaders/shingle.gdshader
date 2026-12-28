shader_type spatial;
// Roof shingles. COLOR.rgb = tint, UV = metres down the slope and across.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	float g = texture(noise_tex, vec2(UV.x * 0.12, UV.y * 1.3)).r;
	float m = texture(noise_tex, wp.xz * 0.23).r;
	float f = texture(noise_tex, wp.xz * 1.1).r;
	vec3 c = COLOR.rgb * (0.66 + 0.6 * g);
	float moss = smoothstep(0.56, 0.68, m + (f - 0.5) * 0.35) * smoothstep(0.1, 0.5, normalize(wn).y);
	c = mix(c, mix(lin(vec3(0.31, 0.345, 0.205)), lin(vec3(0.45, 0.45, 0.27)), f), moss * 0.85);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
