shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "wind.gdshaderinc"
// Leaf cards. COLOR.r = light (0 inner, 1 outer), COLOR.g = random, COLOR.b = sway.
uniform sampler2D leaf_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 dark : source_color = vec3(0.20, 0.25, 0.15);
uniform vec3 light : source_color = vec3(0.46, 0.50, 0.27);
uniform float sway = 0.35;
// Leaves this near the camera (metres) shrink away: nobody wants to look at the inside of a tree.
uniform vec2 clear_near = vec2(0.5, 1.5);
varying vec3 tint;
void vertex() {
	vec2 push = wind_push(VERTEX.xz * 0.35, TIME, sway) * COLOR.b;
	VERTEX.xz += push;
	VERTEX.y += sin(TIME * 5.0 + VERTEX.x * 3.0 + VERTEX.z * 2.0) * 0.018 * COLOR.b;
	tint = mix(dark, light, clamp(COLOR.r + (COLOR.g - 0.5) * 0.35, 0.0, 1.0));
}
void fragment() {
	vec4 t = texture(leaf_tex, UV);
	ALPHA = t.a;
	if (!IN_SHADOW_PASS) ALPHA *= smoothstep(clear_near.x, clear_near.y, length(VERTEX));
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = tint * (0.62 + 0.62 * t.r);
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = tint * 0.55;
	// cards carry the normal of the crown on both sides; undo the engine flip of back faces
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
