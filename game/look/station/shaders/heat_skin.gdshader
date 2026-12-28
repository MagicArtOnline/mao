shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Heat over any surface: the same mesh drawn once more on top of its own material, and only while it is warm. The surface dulls
// and chars where the heat came in, then its cracks glow. heat follows the coarse band only (0 cool, about 0.4 warm, 1 hot).
#include "surface.gdshaderinc"
uniform float heat = 0.0;
// where the heat came in, in the mesh's own space, and how far it spreads from there
uniform vec3 touch = vec3(0.0);
uniform float reach = 0.4;
// 0 glows in cracks (wood, stone, cloth, clay), 1 glows as a whole (metal)
uniform float even = 0.0;
varying vec3 op;
varying vec3 on;

void vertex() {
	op = VERTEX;
	on = NORMAL;
}

void fragment() {
	vec3 n = normalize(on);
	float fine = tri_noise(op, n, 1.7);
	float bend = tri_noise(op, n, 0.8) - 0.5;
	float line = abs(tri_noise(op + bend * 0.12 + 3.1, n, 0.42) - 0.5);
	float crack = mix(smoothstep(0.030, 0.004, line), 0.55 + 0.45 * fine, even);
	float near = exp(-pow(distance(op, touch) / (reach * mix(0.7, 1.15, heat)), 2.0));
	float q = clamp(crack * near * heat * 1.3 + near * smoothstep(0.55, 1.0, heat) * fine * 0.35, 0.0, 1.0);
	// iron goes a dull red as a whole, with the grain of its scale still showing
	q *= mix(1.0, 0.30 + 0.32 * fine, even);
	vec3 ember = mix(vec3(0.42, 0.035, 0.006), vec3(1.0, 0.24, 0.035), smoothstep(0.18, 0.65, q));
	ember = mix(ember, vec3(1.0, 0.62, 0.26), smoothstep(0.75, 1.0, q));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION = ember * q * 1.8;
#else
	EMISSION = ember * q * mix(1.6, 2.4, heat);
#endif
	ALBEDO = lin(vec3(0.15, 0.12, 0.11));
	ROUGHNESS = 0.92;
	ALPHA = clamp(near * smoothstep(0.0, 1.0, heat) * mix(0.70, 0.30, even) * (0.7 + 0.5 * fine) + q, 0.0, 0.96);
}
