shader_type spatial;
// Rock: form comes from the mesh. COLOR.r = worn edge, COLOR.g = height within the stone.
#include "surface.gdshaderinc"
#include "sky_light.gdshaderinc"
uniform vec3 base : source_color = vec3(0.41, 0.40, 0.375);
uniform float moss = 1.0;
uniform float soot = 0.0;
varying vec3 wp;
varying vec3 wn;
varying float sky;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	sky = sky_at(wp + wn * 0.3);
}
void fragment() {
	vec3 n = normalize(wn);
	float a = tri_noise(wp, n, 0.16);
	float b = tri_noise(wp, n, 0.7);
	// slow tilted strata, barely visible
	float band = texture(noise_tex, vec2(wp.y * 0.30 + wp.x * 0.07, 0.31 + a * 0.05)).r;
	vec3 col = base * (0.74 + 0.38 * a + 0.07 * (b - 0.5) + 0.26 * (band - 0.5));
	col = mix(col, col * vec3(0.80, 0.84, 0.95), smoothstep(0.2, -0.5, n.y));
	float worn = smoothstep(0.30, 0.95, COLOR.r + (b - 0.5) * 0.45);
	col = mix(col, base * 1.42, worn * 0.55);
	col *= mix(0.55, 1.0, smoothstep(0.0, 0.30, COLOR.g + (b - 0.5) * 0.12));
	float m = smoothstep(0.60, 0.78, n.y + (a - 0.5) * 1.1 + (b - 0.5) * 0.45) * moss;
	col = mix(col, mix(lin(vec3(0.33, 0.365, 0.22)), lin(vec3(0.49, 0.48, 0.30)), b), m * 0.8);
	col = mix(col, vec3(0.012), soot * smoothstep(0.35, 0.75, a + 0.25));
	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.97, m);
	SPECULAR = 0.35;
	const float e = 0.04;
	vec3 g = vec3(tri_noise(wp + vec3(e, 0, 0), n, 0.7), tri_noise(wp + vec3(0, e, 0), n, 0.7), tri_noise(wp + vec3(0, 0, e), n, 0.7)) - b;
	float amp = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
	vec3 nn = normalize(n - (g - n * dot(g, n)) * 0.55 * amp);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	AO = sky_ambient(sky);
	EMISSION = sky_less_fill(sky, ALBEDO, NORMAL, VIEW, ROUGHNESS, vec3(0.0), VIEW_MATRIX);
}
