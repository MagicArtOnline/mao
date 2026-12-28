// PLACEHOLDER-QUALITY stylised look, written for this project: banded (cel) diffuse, a soft rim light, vertex colours as
// the paint, an optional heat glow and an optional gentle sway. No imported code or assets.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform float bands = 3.0;
uniform vec4 rim_color : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform float rim_power = 3.0;
uniform float rim_amount = 0.22;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.55, 0.25, 1.0);
uniform float sway = 0.0;
uniform float alpha = 1.0;

varying vec3 paint;

void vertex() {
	paint = COLOR.rgb;
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.x += sin(TIME * 1.6 + wp.x * 0.9 + wp.z * 0.7) * sway;
	}
}

void fragment() {
	ALBEDO = paint * tint.rgb;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_color.rgb * rim * rim_amount + glow_color.rgb * heat * (0.55 + 0.6 * rim);
	ALPHA = alpha;
}

void light() {
	float d = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float q = clamp(floor(d * bands + 0.35) / bands, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * q / PI;
}
