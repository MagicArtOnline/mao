// Embers: small bright kites stretched along their motion, light in the middle, coloured outside, dark at the edge.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
#include "motes.gdshaderinc"
uniform vec4 core_color : source_color;
uniform vec4 rim_color : source_color;
uniform float gain = 1.0;

void vertex() {
	float age = now - MODEL_MATRIX[1].x;
	float life = max(MODEL_MATRIX[1].y, 0.001);
	age01 = clamp(age / life, 0.0, 1.0);
	mote_seed = MODEL_MATRIX[2].z;
	float alive = step(0.0, age) * step(age, life);
	float size = MODEL_MATRIX[1].z * alive * (1.0 - age01 * age01);
	vec3 at = (VIEW_MATRIX * vec4(mote_position(MODEL_MATRIX, age), 1.0)).xyz;
	vec3 next = (VIEW_MATRIX * vec4(mote_position(MODEL_MATRIX, age + 0.03), 1.0)).xyz;
	vec2 along = next.xy - at.xy;
	along = length(along) > 0.0001 ? normalize(along) : vec2(0.0, 1.0);
	float stretch = 1.0 + min(length(next - at) * 40.0, 2.2);
	vec2 corner = along * VERTEX.y * 2.0 * stretch + vec2(-along.y, along.x) * VERTEX.x * 2.0;
	VERTEX = at + vec3(corner * size, 0.0);
}

void fragment() {
	float d = abs(UV.x - 0.5) * 2.0 + abs(UV.y - 0.5) * 2.0;
	float soft = max(fwidth(d), 0.02);
	vec3 c = mix(core_color.rgb * gain, COLOR.rgb * gain, smoothstep(0.12, 0.45, d + age01 * 0.4));
	ALBEDO = mix(c, rim_color.rgb, smoothstep(0.72, 0.86, d) * 0.8);
	ALPHA = (1.0 - smoothstep(1.0 - soft, 1.0, d)) * (1.0 - smoothstep(0.7, 1.0, age01));
}
