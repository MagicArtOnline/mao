shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "wind.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable;
uniform float power = 3.2;
void vertex() {
	// upright billboard that leans with the wind
	vec3 c = NODE_POSITION_WORLD;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - c));
	vec3 p = c + right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	float t = 1.0 - UV.y;
	p.xz += wind.xy * t * t * 0.32 * (0.4 + gust(c.xz, TIME));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}
float tongue(vec2 p, float x, float w, float h, float s) {
	float n = texture(noise_tex, vec2(p.x * 0.28 + s, p.y * 0.30 - TIME * 0.62 + s * 3.0)).r - 0.5;
	float n2 = texture(noise_tex, vec2(p.x * 0.7 - s, p.y * 0.65 - TIME * 1.1)).r - 0.5;
	float y = p.y / h;
	float cx = x * (1.0 - y * 0.6) + n * 0.85 * y;
	float width = w * sqrt(max(y, 0.0) + 0.12) * pow(max(1.0 - y - n2 * 0.5, 0.0), 0.8) * 1.6;
	width = max(width, 0.002);
	return (1.0 - smoothstep(width * 0.25, width, abs(p.x - cx))) * (1.0 - smoothstep(0.78, 1.0, y));
}
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float f = tongue(p, 0.0, 0.42, 0.95, 0.13);
	f = max(f, tongue(p, -0.30, 0.26, 0.62, 0.47) * 0.9);
	f = max(f, tongue(p, 0.31, 0.24, 0.55, 0.71) * 0.9);
	f *= smoothstep(0.0, 0.07, p.y);
	float heat = f * (1.15 - p.y * 0.75);
	vec3 c = mix(vec3(0.85, 0.10, 0.015), vec3(1.0, 0.38, 0.06), smoothstep(0.15, 0.55, heat));
	c = mix(c, vec3(1.0, 0.78, 0.42), smoothstep(0.55, 1.0, heat));
	ALBEDO = drained(c * f * power, 0.0);
	ALPHA = f * 0.55;
}
