// Mana on its way: a body of light that flows along a curve, thick and bright at the head and torn into wisps behind it. The strip is
// always turned to the camera and covers only the part of the path between tail and head.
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
uniform float width = 0.09;      // metres from edge to edge at the head
uniform float seed = 0.0;
uniform float flow = 0.0;        // seconds, moves the wisps
uniform float droop = 0.0;       // metres the far end has fallen
uniform float gaps = 0.0;        // it breaks into clots: it never became whole
uniform float fray = 0.0;        // it opens at the end and thins into nothing
uniform float blunt = 0.0;       // it is stopped flat, as if by a wall
uniform float turned = 0.0;      // how far the body has become the second colour, from the head back
uniform float strength = 1.0;
uniform float gain = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 turn_color : source_color;
uniform vec4 core_color : source_color;
varying float along;
varying float near_fade;

vec3 curve(float t) {
	float r = 1.0 - t;
	vec3 at = r * r * r * p0 + 3.0 * r * r * t * p1 + 3.0 * r * t * t * p2 + t * t * t * p3;
	return at - vec3(0.0, droop * t * t, 0.0);
}

void vertex() {
	along = UV.x;
	float path = mix(tail, head, along);
	vec3 at = curve(path);
	vec3 tangent = normalize(curve(path + 0.01) - curve(path - 0.01) + vec3(0.0, 0.00001, 0.0));
	vec3 eye = CAMERA_POSITION_WORLD - at;
	vec3 across = normalize(cross(tangent, eye) + vec3(0.0, 0.00001, 0.0));
	near_fade = smoothstep(0.25, 0.7, length(eye));
	VERTEX = (VIEW_MATRIX * vec4(at + across * VERTEX.y * width * (0.5 + 1.1 * fray * along * along), 1.0)).xyz;
}

void fragment() {
	float side = UV.y * 2.0 - 1.0;
	float n = texture(noise_tex, vec2(along * 0.9 - flow * 1.7 + seed, side * 0.16 + seed * 5.0)).r;
	float fine = texture(noise_tex, vec2(along * 2.3 - flow * 2.9 - seed, side * 0.42 + seed * 3.0)).r;
	// the head is round and full, the tail narrows and is eaten away
	float shape = mix(0.30, 0.92, smoothstep(0.0, 0.85, along)) * sqrt(smoothstep(0.0, 0.10 * (1.0 - blunt) + 0.004, 1.0 - along));
	float d = abs(side + (n - 0.5) * 0.9 * (1.0 - along * 0.7)) / max(shape, 0.02);
	float torn = mix(0.75, 0.12, smoothstep(0.25, 0.95, along)) + 0.7 * fray * along;
	float body = 1.0 - smoothstep(0.1, 1.0, d + (fine - 0.35) * torn * 1.7);
	if (gaps > 0.0) body *= smoothstep(0.30, 0.55, texture(noise_tex, vec2(along * 1.4 + seed, seed * 2.0)).r + 0.35 * (1.0 - gaps));
	body *= smoothstep(0.0, 0.35, along);
	float core = pow(body, 2.5) * smoothstep(0.35, 1.0, along);
	vec3 tint = mix(body_color.rgb, turn_color.rgb, smoothstep(1.0 - turned, 1.25 - turned, along + 0.25 * turned));
	float a = body * strength * near_fade * smoothstep(1.0, 0.75, abs(side));
	ALBEDO = drained(mix(tint, core_color.rgb, core * 0.75) * gain * (0.55 + 0.9 * core) * a, MAGIC_KEEP);
	ALPHA = a * 0.72;
}
