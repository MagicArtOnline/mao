// Dust: rounded clods and puffs in the colour of the ground. Lit by the scene like the ground is, so it never glows at night.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "motes.gdshaderinc"

void vertex() {
	float age = now - MODEL_MATRIX[1].x;
	float life = max(MODEL_MATRIX[1].y, 0.001);
	age01 = clamp(age / life, 0.0, 1.0);
	mote_seed = MODEL_MATRIX[2].z;
	float alive = step(0.0, age) * step(age, life);
	float size = MODEL_MATRIX[1].z * alive * (0.55 + 1.1 * sqrt(age01));
	float turn = mote_seed * 6.2831 + age * (mote_seed - 0.5) * 3.0;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0;
	vec3 at = (VIEW_MATRIX * vec4(mote_position(MODEL_MATRIX, age), 1.0)).xyz + vec3(corner * size, 0.0);
	// nearer to the eye along its own ray by its own size: same place on screen, not cut flat by the ground
	VERTEX = at * (1.0 - 1.6 * size / max(length(at), 0.5));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	// low uneven lobes: a designed puff, not a round blur
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float edge = 0.86 + 0.06 * sin(angle * 4.0 + mote_seed * 20.0) + 0.05 * sin(angle * 7.0 - mote_seed * 9.0);
	float d = length(p) / edge;
	ALBEDO = COLOR.rgb * mix(0.84, 1.08, smoothstep(-0.7, 0.6, -p.y));
	ALPHA = (1.0 - smoothstep(0.45, 1.0, d)) * 0.6 * (1.0 - age01 * age01);
}
