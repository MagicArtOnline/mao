// Mana in a crack of old wood: a thin line of light, broken in places, that creeps towards the trunk.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
uniform float glow = 1.0;
uniform float gain = 1.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float broken = texture(noise_tex, vec2(UV.x * 0.30 + at.x * 0.13, at.z * 0.21)).r;
	float creeping = texture(noise_tex, vec2(UV.x * 0.4 + TIME * 0.02, 0.37 + at.z * 0.1)).r;
	float a = smoothstep(0.30, 0.56, broken) * (0.45 + 0.75 * smoothstep(0.4, 0.65, creeping));
	float middle = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = mix(deep.rgb, mix(mana.rgb, vec3(1.0), 0.12), middle) * a * glow * gain * 0.7;
	ALPHA = a * 0.8;
}
