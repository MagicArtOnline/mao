// A small body of light: mana gathering at the hand, the bright moment of a landing, a fizzle. A soft core inside wisps that turn and
// tear; turned to the camera, but with no disc or star to see.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 center;
uniform float size = 0.1;        // radius in metres
uniform float core = 1.0;        // how much of it is white-hot
uniform float torn = 0.5;        // 0 a calm ball, 1 mostly flying wisps
uniform float open = 0.0;        // the middle empties as it blows apart
uniform float turn = 0.0;
uniform float seed = 0.0;
uniform float strength = 1.0;
uniform float gain = 1.0;
uniform float cover = 0.6;       // how much it hides what is behind it: light on a pale morning needs a body
uniform vec4 body_color : source_color;
uniform vec4 edge_color : source_color;
uniform vec4 core_color : source_color;

void vertex() {
	vec3 at = (VIEW_MATRIX * vec4(center, 1.0)).xyz + vec3(VERTEX.xy * 2.0 * size, 0.0);
	// towards the eye along its own ray, so that a surface does not cut it
	VERTEX = at * (1.0 - min(size * 0.9, 0.25) / max(length(at), 0.5));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float s = sin(turn);
	float c = cos(turn);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * p;
	// noise bent round the middle: curling wisps, not blots and not rays
	vec2 dir = q / max(d, 0.001);
	float n = texture(noise_tex, dir * 0.10 + vec2(seed, seed * 3.0) + q * 0.16).r;
	float fine = texture(noise_tex, q * 0.33 + vec2(seed * 5.0, -turn * 0.12)).r;
	float reach = mix(0.62, 0.28 + 1.25 * n * n * 1.6, torn);
	float body = 1.0 - smoothstep(0.0, 1.0, d / max(reach, 0.05) + (fine - 0.5) * torn * 0.9);
	body *= mix(1.0, smoothstep(open * 0.7, open * 0.7 + 0.35, d), step(0.001, open));
	body *= smoothstep(1.0, 0.75, d);
	float middle = core * pow(max(1.0 - d / 0.42, 0.0), 1.5) * (1.0 - open);
	float a = clamp(body * body + middle, 0.0, 1.0) * strength;
	vec3 tint = mix(edge_color.rgb, body_color.rgb, smoothstep(0.08, 0.5, body));
	tint = mix(tint, core_color.rgb, clamp(middle * 1.3 + smoothstep(0.75, 1.0, body) * 0.4 * core, 0.0, 1.0));
	ALBEDO = drained(tint * gain * a * (0.7 + middle), MAGIC_KEEP);
	ALPHA = a * cover;
}
