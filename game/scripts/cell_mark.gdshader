shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Marks a cell of the ground on whatever surface is there: a soft patch with a ring round it, projected through the depth
// buffer inside a box around the cell. An interaction highlight, not a part of the world.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(1.0, 0.72, 0.36);
varying flat vec3 middle;

void vertex() {
	middle = MODEL_MATRIX[3].xyz;
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 p = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz - middle;
	// distance from a well rounded cell: about 0 on its faces
	float d = length(max(abs(p) - vec3(0.18), vec3(0.0))) - 0.34;
	float patch_in = smoothstep(0.14, -0.20, d) * 0.16;
	float ring = smoothstep(0.055, 0.012, abs(d - 0.09)) * 0.62;
	ALBEDO = tint;
	ALPHA = max(patch_in, ring);
}
