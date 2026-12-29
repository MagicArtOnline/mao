// Light laid on the surface of one object: heat soaking in from the contact, char on what can char, or the sweep of a reading. Drawn on a box around
// the object, on whatever surface is behind it; nothing outside the object's own box is touched.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "surface.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform mat4 to_local;           // world to the object
uniform vec3 half_size = vec3(0.35);
uniform vec3 middle = vec3(0.0); // of the box, in the object
uniform float foot = -1000.0;    // world height of the object's lowest point: the ground it stands on keeps its own look
uniform vec3 touch;              // the contact, in the object
uniform vec3 toward;             // a sweep's direction, in the object
uniform float radius = 0.2;      // how far the heat has come, metres
uniform float cracks = 0.6;      // how much of it runs in veins ahead of the patch
uniform float char_amount = 0.0;
uniform float strength = 0.0;
uniform float sweep = -1.0;      // 0..1 across the object; below 0: this is heat, not a reading
uniform float seed = 0.0;
uniform float gain = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 edge_color : source_color;
uniform vec4 core_color : source_color;

float cloud(vec3 p, float scale) {
	return (texture(noise_tex, p.xy * scale + seed).r + texture(noise_tex, p.yz * scale + seed * 2.0).r + texture(noise_tex, p.zx * scale - seed).r) / 3.0;
}

void fragment() {
	vec3 place = surface_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 p = (to_local * vec4(place, 1.0)).xyz;
	vec3 out_by = abs(p - middle) - half_size;
	float inside = 1.0 - smoothstep(0.0, 0.03, max(out_by.x, max(out_by.y, out_by.z))) * smoothstep(0.015, 0.07, place.y - foot);
	float n = cloud(p, 0.55);
	float light = 0.0;
	float dark = 0.0;
	vec3 color = body_color.rgb;
	if (sweep >= 0.0) {
		// one soft band passes over the thing and leaves the surface as it was
		float reach = dot(abs(toward), half_size);
		float at = dot(p - middle, toward) / max(reach, 0.01) * 0.5 + 0.5 + (n - 0.5) * 0.35;
		float front = at - mix(-0.15, 1.15, sweep);
		light = exp(-pow(front / (front > 0.0 ? 0.035 : 0.16), 2.0)) * 0.55;
		color = mix(body_color.rgb, core_color.rgb, light);
	} else {
		float d = length(p - touch) / max(radius, 0.01);
		float edge = d + (n - 0.5) * 2.2;
		float patch_of_heat = 1.0 - smoothstep(0.15, 1.0, edge);
		// veins: thin places where two noises meet, reaching further than the patch
		float vein = 1.0 - smoothstep(0.0, 0.055, abs(cloud(p + 3.7, 0.8) - 0.5));
		vein *= (1.0 - smoothstep(0.5, 1.9, edge)) * cracks;
		light = clamp(patch_of_heat + vein * 0.9, 0.0, 1.0);
		// it cools through its own colours: white-hot only close to the contact and only while it is strong, then yellow, orange, dull red
		float heat = light * min(strength, 1.0) * (1.15 - 0.45 * min(d, 1.5));
		color = mix(edge_color.rgb, body_color.rgb, smoothstep(0.04, 0.45, heat));
		color = mix(color, mix(body_color.rgb, core_color.rgb, 0.38), smoothstep(0.45, 0.80, heat));
		color = mix(color, core_color.rgb, smoothstep(0.86, 1.10, heat));
		dark = char_amount * (1.0 - smoothstep(0.55, 1.5, edge)) * (0.7 + 0.5 * n);
	}
	float a = light * strength * inside;
	float lift = gain;
	if (sweep >= 0.0) {
		// a reading is a hint on the surface, never a cover over it; light adds up in linear space in Forward+, so far less is needed there
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		lift = 0.8;
#else
		lift = 0.22;
#endif
		// in a closer look the wave of the grey says it (look/reading), and the band would show on the ground behind the thing
		a *= 0.8 * step(mao_drain, 0.0);
	}
	ALBEDO = drained(color * lift * a, MAGIC_KEEP);
	ALPHA = clamp(max(sweep >= 0.0 ? 0.0 : a * 0.5, dark * inside), 0.0, 1.0);
}
