// The cold air that stands over the shard: a tall, faint veil, slowly rising, always turned to the viewer. It is what is seen from afar,
// so it thins out for somebody who is near.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
uniform float glow = 1.0;
varying float seen;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - middle;
	vec3 side = normalize(vec3(to.z, 0.0, -to.x) + vec3(0.0001, 0.0, 0.0));
	VERTEX = side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	seen = smoothstep(4.0, 13.0, length(to.xz));
}

void fragment() {
	float up = 1.0 - UV.y;
	float side = abs(UV.x * 2.0 - 1.0);
	float n = texture(noise_tex, vec2(UV.x * 0.55, UV.y * 0.35 + TIME * 0.012)).r;
	float wisps = texture(noise_tex, vec2(UV.x * 1.3 + 0.4, UV.y * 0.5 + TIME * 0.021)).r;
	float width = mix(0.55, 0.95, up);
	float body = smoothstep(width, 0.0, side + (n - 0.5) * 0.7) * smoothstep(1.0, 0.25, up) * smoothstep(0.0, 0.12, up);
	ALBEDO = drained(mix(mix(deep.rgb, mana.rgb, 0.45), vec3(0.62, 0.70, 0.88), 0.45) * body * (0.35 + 0.9 * wisps) * 0.24 * glow * seen, MAGIC_KEEP);
}
