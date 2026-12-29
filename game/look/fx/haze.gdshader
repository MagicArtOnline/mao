// Air over something hot: the picture behind it wavers in a rising column. Only where the renderer can hand back the screen cheaply; the
// Compatibility renderer never shows it (heat_fx.gd).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
#endif
uniform vec3 center;             // foot of the column
uniform vec2 size = vec2(0.35, 1.0);
uniform float flow = 0.0;
uniform float seed = 0.0;
uniform float strength = 0.0;

void vertex() {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - center) + vec3(0.00001, 0.0, 0.0));
	vec3 at = (VIEW_MATRIX * vec4(center + right * VERTEX.x * 2.0 * size.x + vec3(0.0, (VERTEX.y + 0.42) * size.y, 0.0), 1.0)).xyz;
	VERTEX = at * (1.0 - 0.3 / max(length(at), 0.5));
}

void fragment() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALPHA = 0.0;
#else
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float a = texture(noise_tex, vec2(p.x * 0.16 + seed, p.y * 0.42 - flow * 0.55)).r - 0.5;
	float b = texture(noise_tex, vec2(p.x * 0.23 - seed, p.y * 0.60 - flow * 0.80)).r - 0.5;
	float mask = pow(clamp(1.0 - p.x * p.x, 0.0, 1.0), 2.0) * smoothstep(0.0, 0.25, p.y) * smoothstep(1.0, 0.35, p.y) * strength;
	vec2 bend = vec2(a, b) * 0.030 * mask / max(-VERTEX.z * 0.45, 0.6);
	ALBEDO = drained(textureLod(screen_tex, SCREEN_UV + bend, 0.0).rgb, 0.0);
	ALPHA = smoothstep(0.0, 0.12, mask);
#endif
}
