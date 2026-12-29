shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
// Light core, coloured body, dark rim: readable on bright and dark ground alike.
uniform float energy = 3.0;
uniform float rim = 0.0;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	mat4 m = mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float d = mix(length(p), p.x * 1.6 + p.y, 0.6);
	float body = smoothstep(0.62, 0.15, d);
	float core = smoothstep(0.26, 0.05, d);
	float edge = smoothstep(1.0, 0.62, d) * rim;
	ALBEDO = drained((COLOR.rgb * body * energy + vec3(1.0, 0.90, 0.72) * core * energy) * COLOR.a, 0.0);
	ALPHA = clamp(max(body * 0.6, edge * 0.55), 0.0, 1.0) * COLOR.a;
}
