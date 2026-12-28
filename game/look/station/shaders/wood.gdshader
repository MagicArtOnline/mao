shader_type spatial;
// Hand-cut timber and other small solids. COLOR.rgb = tint, UV = metres (x along the grain).
#include "color.gdshaderinc"
#include "sky_light.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float grain = 1.0;
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float ember = 0.0;
varying vec3 wn;
varying vec3 wp;
varying float sky;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	sky = sky_at(wp + normalize(wn) * 0.3);
}
void fragment() {
	float g = texture(noise_tex, vec2(UV.x * 0.10, UV.y * 1.5)).r;
	float g2 = texture(noise_tex, vec2(UV.x * 0.35, UV.y * 5.0) + 0.4).r;
	float blot = texture(noise_tex, UV * 0.35 + 0.2).r;
	vec3 c = lin(COLOR.rgb);
	float k = mix(1.0, 0.62 + 0.52 * g + 0.26 * g2, grain);
	c *= k * (0.86 + 0.28 * blot);
	// weather: tops bleach, undersides stay dark
	c = mix(c, vec3(dot(c, vec3(0.33))) * vec3(1.18, 1.15, 1.08), 0.30 * smoothstep(0.1, 0.9, normalize(wn).y) * grain);
	c = mix(c, c * smoothstep(0.30, 0.42, g + 0.10), 0.7 * grain);
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	AO = sky_ambient(sky);
	EMISSION = sky_less_fill(sky, ALBEDO * (1.0 - metal), NORMAL, VIEW, ROUGHNESS, vec3(0.0), VIEW_MATRIX);
	if (ember > 0.0) {
		float crack = smoothstep(0.52, 0.66, texture(noise_tex, UV * vec2(1.4, 2.2)).r);
		float hot = smoothstep(0.55, 0.1, length(wp.xz - NODE_POSITION_WORLD.xz)) * crack;
		float pulse = 0.75 + 0.25 * sin(TIME * 2.1 + UV.x * 9.0);
		EMISSION += vec3(1.0, 0.20, 0.03) * hot * pulse * ember;
	}
}
