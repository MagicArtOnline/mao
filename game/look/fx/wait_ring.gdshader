// The waiting ring beside a target: the caster's own trace layer. One notch for each beat left, one dot for each repeat left.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"

uniform vec3 center;
uniform float size = 0.3;        // half the quad's edge, metres
uniform int notches = 0;
uniform int dots = 0;
uniform float strength = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 core_color : source_color;
uniform vec4 rim_color : source_color;
varying vec2 p;

void vertex() {
	p = VERTEX.xy * 2.0;
	vec3 at = (VIEW_MATRIX * vec4(center, 1.0)).xyz + vec3(p * size, 0.0);
	// a little nearer to the eye along its own ray: same place on screen, not buried in the surface
	VERTEX = at * (1.0 - 0.14 / max(length(at), 0.5));
}

float ink(float d, float half_line) {
	float px = max(fwidth(d), 0.001);
	return 1.0 - smoothstep(half_line - px * 0.5, half_line + px, d);
}

void fragment() {
	vec3 color = body_color.rgb;
	float len = length(p);
	float turn = atan(p.x, p.y);                       // 0 at the top, clockwise
	float ring = abs(len - 0.5);
	float shape = ink(ring, 0.014) * 0.55;
	float under = ink(ring, 0.045);
	float step_n = 6.28318 / float(max(notches, 1));
	float near = (round(turn / step_n)) * step_n;
	vec2 dir = vec2(sin(near), cos(near));
	vec2 q = vec2(dot(p, vec2(dir.y, -dir.x)), dot(p, dir) - 0.5);
	float tick = max(abs(q.x) - 0.045, abs(q.y) - 0.13);
	if (notches > 0) { shape = max(shape, ink(tick, 0.012)); under = max(under, ink(tick, 0.055)); }
	float step_d = 0.3927;                             // sixteen places, the most repeats a wait can have
	float first = -float(dots - 1) * 0.5;
	float slot = clamp(round(turn / step_d - first), 0.0, float(max(dots - 1, 0))) + first;
	vec2 dot_at = 0.86 * vec2(sin(slot * step_d), cos(slot * step_d));
	float bead = length(p - dot_at);
	if (dots > 0) { shape = max(shape, ink(bead, 0.05)); under = max(under, ink(bead, 0.09)); color = mix(color, core_color.rgb, ink(bead, 0.05) * 0.75); }
	ALBEDO = drained(mix(rim_color.rgb, mix(color, core_color.rgb, 0.25), shape), MAGIC_KEEP);
	ALPHA = max(shape, under * 0.6) * strength;
}
