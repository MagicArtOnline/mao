shader_type spatial;
// Distant land: big flat planes, two values, no small detail.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}
void fragment() {
	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 smooth_n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float r = length(wp.xz);
	float f = smoothstep(90.0, 260.0, r);
	vec3 n = normalize(mix(smooth_n, facet, f * 0.35));
	NORMAL = n;
	float up = dot(n, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz));
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	vec3 grass = mix(lin(vec3(0.36, 0.40, 0.235)), lin(vec3(0.60, 0.515, 0.32)), smoothstep(0.36, 0.60, big * 0.65 + mid * 0.35));
	float hz = texture(noise_tex, wp.xz * 0.0016).r;
	vec3 heath = mix(lin(vec3(0.34, 0.385, 0.27)), lin(vec3(0.50, 0.46, 0.33)), smoothstep(0.35, 0.65, hz));
	vec3 stone = lin(vec3(0.47, 0.47, 0.465));
	vec3 land = mix(heath, stone, smoothstep(0.80, 0.62, up + (hz - 0.5) * 0.2));
	ALBEDO = mix(grass, land, f);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
