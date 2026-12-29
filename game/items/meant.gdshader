// Light along the edges of the one thing the key would take now.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.90, 0.68);
uniform float calm = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.7);
	ALBEDO = tint * (0.07 + 0.75 * rim);
	ALPHA = mix(0.72 + 0.28 * sin(TIME * 4.0), 0.8, calm);
}
