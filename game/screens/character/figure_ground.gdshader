shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// What the figure on the page stands on: its shadow, and a thin ring of light with a fainter one round it.
uniform vec3 light : source_color;
uniform float strength = 0.6;

float ring(float d, float at, float width) {
	return smoothstep(width, 0.0, abs(d - at));
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float shadow = smoothstep(0.42, 0.05, d) * 0.75;
	float line = ring(d, 0.56, 0.012) + 0.35 * ring(d, 0.72, 0.008);
	float glow = smoothstep(0.62, 0.30, d) * 0.16 + ring(d, 0.56, 0.14) * 0.22;
	float lit = clamp((line + glow) * strength, 0.0, 1.0);
	ALBEDO = mix(vec3(0.0), light * 1.25, lit / max(lit + shadow, 0.001));
	ALPHA = clamp(lit + shadow, 0.0, 1.0);
}
