// Flowers and grass tufts: cut-out cross quads with a gentle sway that is zero at the root.
shader_type spatial;
render_mode cull_disabled, specular_disabled, unshaded;
uniform sampler2D tex : source_color, filter_linear;
uniform float sway = 0.07;
void vertex() {
	float h = 1.0 - UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 2.1 + wp.x * 1.7 + wp.z * 1.3) * sway * h;
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
