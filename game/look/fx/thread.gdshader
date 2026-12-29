// A quiet thread of mana on its way to somebody: a long soft ribbon with a fine bright line in it, thin at both ends, that sways a little.
// Unlike stream.gdshader it has no head and no force. The strip always turns to the camera and covers the path from tail to head.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 p0;
uniform vec3 p1;
uniform vec3 p2;
uniform vec3 p3;
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float width = 0.08;
uniform float seed = 0.0;
uniform float flow = 0.0;        // seconds
uniform float strength = 1.0;
uniform float gain = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 core_color : source_color;
varying float along;
varying float near_fade;

vec3 curve(float t) {
	float r = 1.0 - t;
	vec3 at = r * r * r * p0 + 3.0 * r * r * t * p1 + 3.0 * r * t * t * p2 + t * t * t * p3;
	// it sways more the further it still has to go, and not at all where it arrives
	float loose = r * smoothstep(0.0, 0.2, t) * 0.16;
	return at + vec3(sin(t * 9.0 + seed * 40.0 + flow * 0.9), 0.6 * sin(t * 7.0 + seed * 23.0 - flow * 0.7), cos(t * 8.0 + seed * 31.0 + flow * 0.8)) * loose;
}

void vertex() {
	along = UV.x;
	float path = mix(tail, head, along);
	vec3 at = curve(path);
	vec3 tangent = normalize(curve(path + 0.01) - curve(path - 0.01) + vec3(0.0, 0.00001, 0.0));
	vec3 eye = CAMERA_POSITION_WORLD - at;
	vec3 across = normalize(cross(tangent, eye) + vec3(0.0, 0.00001, 0.0));
	near_fade = smoothstep(0.35, 1.1, length(eye));
	// never thinner than a pixel or two, so a far thread does not flicker
	float least = length(eye) * 0.0045;
	VERTEX = (VIEW_MATRIX * vec4(at + across * VERTEX.y * max(width, least), 1.0)).xyz;
}

void fragment() {
	float side = abs(UV.y * 2.0 - 1.0);
	float n = texture(noise_tex, vec2(along * 0.45 - flow * 0.10 + seed, seed * 5.0)).r;
	float ends = smoothstep(0.0, 0.45, along) * smoothstep(1.0, 0.80, along);
	float body = pow(max(1.0 - side, 0.0), 2.2) * mix(0.55, 1.0, smoothstep(0.35, 0.65, n));
	float line = smoothstep(0.20, 0.0, side) * smoothstep(0.40, 0.62, n);
	float a = ends * strength * near_fade;
	ALBEDO = drained((body_color.rgb * body * 1.05 + mix(body_color.rgb, core_color.rgb, 0.55) * line * 0.6) * a * gain, MAGIC_KEEP);
	ALPHA = clamp(body * 0.55 + line * 0.25, 0.0, 1.0) * a;
}
