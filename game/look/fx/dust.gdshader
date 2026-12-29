// Loose matter: soft puffs of dust, smoke and steam torn by noise, and hard chips. Lit by the scene like the ground is, so it never
// glows at night. INSTANCE_CUSTOM: ground, density (above 1: a solid chip), bounce, how much it swells.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "motes.gdshaderinc"
#include "matter_light.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying flat float density;

void vertex() {
	float age = now - MODEL_MATRIX[1].x;
	float life = max(MODEL_MATRIX[1].y, 0.001);
	age01 = clamp(age / life, 0.0, 1.0);
	mote_seed = MODEL_MATRIX[2].z;
	density = INSTANCE_CUSTOM.y;
	float alive = step(0.0, age) * step(age, life);
	bool chip = density > 1.0;
	float size = MODEL_MATRIX[1].z * alive * (chip ? 1.0 : 0.5 + INSTANCE_CUSTOM.w * sqrt(age01));
	float turn = mote_seed * 6.2831 + age * (mote_seed - 0.5) * (chip ? 26.0 * (1.0 - age01) : 2.0);
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0;
	vec3 place = mote_position(MODEL_MATRIX, INSTANCE_CUSTOM, age);
	matter_sky = alive > 0.0 ? matter_sky_at(place + vec3(0.0, 0.2, 0.0)) : 1.0;
	vec3 at = (VIEW_MATRIX * vec4(place, 1.0)).xyz + vec3(corner * size, 0.0);
	// nearer to the eye along its own ray by its own size: same place on screen, not cut flat by the ground
	VERTEX = at * (1.0 - (chip ? 0.3 : 1.2) * size / max(length(at), 0.5));
}

void fragment() {
	AO = sky_ambient(matter_sky);
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (density > 1.0) {
		// a chip: an uneven splinter, light on one facet
		float angle = atan(p.y, p.x);
		float edge = 0.62 + 0.2 * cos(angle * 2.0 + mote_seed * 9.0) + 0.1 * cos(angle * 3.0 - mote_seed * 30.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.3, 1.0, 0.2, 0.0)).xyz + vec3(p.x, -p.y, 0.4) * 0.7);
		ALBEDO = drained(COLOR.rgb * mix(0.55, 1.15, step(0.0, p.x * cos(mote_seed * 40.0) + p.y * sin(mote_seed * 40.0))), 0.0);
		ALPHA = (1.0 - smoothstep(edge - 0.12, edge, d)) * (1.0 - smoothstep(0.8, 1.0, age01));
	} else {
		float n = texture(noise_tex, UV * 0.42 + vec2(mote_seed * 7.3, mote_seed * 3.1 + age01 * 0.08)).r * 0.65
			+ texture(noise_tex, UV * 1.1 - vec2(mote_seed * 2.7, age01 * 0.12)).r * 0.35;
		float body = 1.0 - smoothstep(0.05, 1.0, d + (0.5 - n) * (1.1 + 0.9 * age01));
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(p.x, -p.y, 0.5) * 0.5);
		ALBEDO = drained(COLOR.rgb * mix(0.8, 1.08, n), 0.0);
		ALPHA = body * body * density * smoothstep(0.0, 0.06, age01) * pow(1.0 - age01, 1.3) * smoothstep(1.0, 0.8, d);
	}
}
