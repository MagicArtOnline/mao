// Sparks: hot specks that leave a short streak of their own path behind them, white-hot when they are thrown and dark red when they
// go out. INSTANCE_CUSTOM: ground, heat at birth (0..1; 0 is a dead grey spark, below 0 a mote of mana in its own colour), bounce, trail in seconds.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "motes.gdshaderinc"
uniform float gain = 1.0;
varying flat float hot;
varying vec2 across_along;

void vertex() {
	float age = now - MODEL_MATRIX[1].x;
	float life = max(MODEL_MATRIX[1].y, 0.001);
	age01 = clamp(age / life, 0.0, 1.0);
	mote_seed = MODEL_MATRIX[2].z;
	hot = INSTANCE_CUSTOM.y;
	float alive = step(0.0, age) * step(age, life);
	vec3 at = (VIEW_MATRIX * vec4(mote_position(MODEL_MATRIX, INSTANCE_CUSTOM, age), 1.0)).xyz;
	vec3 was = (VIEW_MATRIX * vec4(mote_position(MODEL_MATRIX, INSTANCE_CUSTOM, max(age - INSTANCE_CUSTOM.w, 0.0)), 1.0)).xyz;
	float pixel = -at.z * 2.0 / (PROJECTION_MATRIX[1][1] * 720.0);
	float size = max(MODEL_MATRIX[1].z * (1.0 - 0.6 * age01), 1.1 * pixel) * alive;
	vec2 way = at.xy - was.xy;
	float far = length(way);
	vec2 along = far > 0.0001 ? way / far : vec2(0.0, 1.0);
	vec2 side = vec2(-along.y, along.x);
	across_along = VERTEX.xy * 2.0;
	vec3 end = VERTEX.y > 0.0 ? at + vec3(along * size, 0.0) : was - vec3(along * size, 0.0);
	VERTEX = end + vec3(side * VERTEX.x * 2.0 * size, 0.0);
}

void fragment() {
	float t = across_along.y * 0.5 + 0.5;                       // 0 at the tail, 1 at the head
	float width = mix(0.25, 1.0, t);
	float body = pow(max(1.0 - abs(across_along.x) / width, 0.0), 1.2) * smoothstep(0.0, 0.7, t) * smoothstep(1.0, 0.86, t);
	// it cools as it flies; a flicker keeps neighbours apart
	float heat = hot * (1.0 - 0.85 * age01) * (0.85 + 0.15 * sin(age01 * 40.0 + mote_seed * 50.0)) * mix(0.72, 1.0, t);
	vec3 glow = mix(vec3(0.45, 0.03, 0.005), vec3(1.0, 0.20, 0.02), smoothstep(0.05, 0.42, heat));
	glow = mix(glow, vec3(1.0, 0.52, 0.12), smoothstep(0.38, 0.66, heat));
	glow = mix(glow, vec3(1.0, 0.88, 0.62), smoothstep(0.62, 0.95, heat));
	vec3 spent = vec3(0.10, 0.09, 0.105);
	float lit = step(0.01, hot);
	float out_now = 1.0 - smoothstep(0.75, 1.0, age01);
	if (hot < 0.0) { glow = COLOR.rgb; heat = 0.6 + 0.4 * body; lit = 1.0; }
	ALBEDO = drained(mix(spent, glow * (0.8 + 1.2 * heat) * gain, lit) * body * out_now, MAGIC_KEEP);
	ALPHA = body * out_now * mix(0.8, 0.75, lit);
}
