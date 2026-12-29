shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "sky_light.gdshaderinc"
// Lit smoke, so the fire warms its foot and the sky cools its top. COLOR.a = life fade.
uniform sampler2D noise_tex : repeat_enable;
uniform vec3 base : source_color = vec3(0.60, 0.60, 0.60);
uniform float density = 0.30;
varying float seed;
varying float sky;
void vertex() {
	seed = INSTANCE_CUSTOM.x;
	sky = sky_at(MODEL_MATRIX[3].xyz);
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x;
	m = m * mat4(vec4(cos(a), -sin(a), 0, 0), vec4(sin(a), cos(a), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	m = m * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = texture(noise_tex, UV * 0.35 + vec2(seed * 0.13, seed * 0.31)).r;
	float a = smoothstep(1.0, 0.1, r + (n - 0.5) * 1.3);
	NORMAL = normalize(vec3(p.x, -p.y, sqrt(max(0.05, 1.0 - r * r))));
	ALBEDO = drained(base, 0.0);
	AO = sky_ambient(sky);
	ALPHA = a * a * density * COLOR.a;
}
// lambert wrap, as before, with the sky fill weakened where little sky is seen
void light() {
	float wrap = max(0.0, dot(NORMAL, LIGHT) + ROUGHNESS) / ((1.0 + ROUGHNESS) * (1.0 + ROUGHNESS));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * sky_share(LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT, sky) * wrap / PI;
}
