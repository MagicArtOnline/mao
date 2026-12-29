shader_type spatial;
// The two test stones. Everything is painted in the stone's own space, so the pattern turns with the body.
// COLOR.r = worn edge, COLOR.g = height within the stone. heat is 0 cool, about 0.4 warm, 1 hot: it follows the coarse
// band only, never the number behind it. touch is where the heat came in, in the stone's own space.
#include "surface.gdshaderinc"
#include "sky_lit.gdshaderinc"
uniform vec3 base : source_color = vec3(0.5);
uniform vec3 vein : source_color = vec3(0.6);
uniform float layered = 0.0;
uniform vec3 bed = vec3(0.0, 1.0, 0.0); // across the layers
uniform float heat = 0.0;
uniform vec3 touch = vec3(0.0, 0.1, 0.35);
varying vec3 op;
varying vec3 on;
varying float sky;

void vertex() {
	op = VERTEX;
	on = NORMAL;
	sky = sky_at((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz) * 0.3);
}

// 1 in the middle of a crack, 0 on the face between cracks
float cracks(vec3 p, vec3 n) {
	float bend = tri_noise(p, n, 0.8) - 0.5;
	float a = abs(tri_noise(p + bend * 0.12 + 3.1, n, 0.26) - 0.5);
	float b = abs(tri_noise(p + bend * 0.08 + 7.7, n, 0.52) - 0.5);
	return max(smoothstep(0.016, 0.003, a), 0.25 * smoothstep(0.012, 0.002, b));
}

void fragment() {
	vec3 n = normalize(on);
	float a = tri_noise(op, n, 0.55);
	float b = tri_noise(op, n, 1.9);
	float bands = texture(noise_tex, vec2(dot(op, bed) * mix(0.9, 2.6, layered) + a * 0.22, 0.31)).r;
	vec3 col = mix(base * 0.78, vein, smoothstep(0.36, 0.66, bands)) * (0.80 + 0.40 * a + 0.22 * (b - 0.5));
	col = mix(col, vein * 1.18, smoothstep(0.35, 0.95, COLOR.r + (b - 0.5) * 0.6) * 0.55);
	col *= mix(0.62, 1.0, smoothstep(0.0, 0.35, COLOR.g));
	float crack = cracks(op, n);
	col *= 1.0 - 0.60 * crack;

	// heat sits deepest near the touch and in the cracks; the face around it dulls first
	float near = exp(-pow(distance(op, touch) / mix(0.24, 0.50, heat), 2.0));
	float seam = crack * mix(near, 1.0, 0.42 + 0.10 * heat);
	float body = near * smoothstep(0.55, 1.0, heat) * (0.35 + 0.65 * b);
	col = mix(col, lin(vec3(0.16, 0.13, 0.125)), clamp(near * heat * 0.75, 0.0, 0.8));
	float q = clamp(seam * heat * 1.25 + body * 0.55, 0.0, 1.0);
	vec3 ember = mix(vec3(0.42, 0.035, 0.006), vec3(1.0, 0.24, 0.035), smoothstep(0.18, 0.65, q));
	ember = mix(ember, vec3(1.0, 0.62, 0.26), smoothstep(0.72, 1.0, q));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION = ember * q * 1.8;
#else
	EMISSION = ember * q * mix(1.6, 2.6, heat) * mix(0.28, 1.0, crack);
#endif

	ALBEDO = col;
	ROUGHNESS = mix(0.72, 0.9, a);
	SPECULAR = 0.4;
	const float e = 0.02;
	float h = b * 0.35 - crack * 0.5;
	vec3 g = vec3(tri_noise(op + vec3(e, 0, 0), n, 1.9) * 0.35 - cracks(op + vec3(e, 0, 0), n) * 0.5,
		tri_noise(op + vec3(0, e, 0), n, 1.9) * 0.35 - cracks(op + vec3(0, e, 0), n) * 0.5,
		tri_noise(op + vec3(0, 0, e), n, 1.9) * 0.35 - cracks(op + vec3(0, 0, e), n) * 0.5) - h;
	vec3 nn = normalize(n - (g - n * dot(g, n)) * 0.75);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
	AO = sky_ambient(sky);
	lit_sky = sky;
	lit_specular = SPECULAR;
}
