shader_type canvas_item;
// The edges of the view sink back while the player sits: a soft dark frame, wide enough to have no visible border.
uniform vec4 tint : source_color = vec4(0.05, 0.06, 0.08, 1.0);
uniform float amount = 0.0;
void fragment() {
	vec2 from = (UV - vec2(0.5, 0.46)) * vec2(1.0, 0.86);
	float edge = smoothstep(0.24, 0.72, length(from));
	COLOR = vec4(tint.rgb, edge * 0.62 * amount);
}
