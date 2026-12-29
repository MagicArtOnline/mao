shader_type spatial;
#define SOFT 0.35
#define SHADE vec3(0.45, 0.42, 0.48)
#define RIM 0.0
#include "drawn_light.gdshaderinc"
uniform vec4 dark : source_color = vec4(0.055, 0.17, 0.20, 1.0);
uniform vec4 middle : source_color = vec4(0.12, 0.42, 0.44, 1.0);
uniform vec4 bright : source_color = vec4(0.55, 0.84, 0.74, 1.0);
uniform vec4 white : source_color = vec4(0.95, 0.93, 0.92, 1.0);
// Where the irises are, metres from their rest: left x y, right x y.
uniform vec4 look = vec4(0.0);
uniform float wide = 1.0;  // the pupil
const vec2 SIZE = vec2(0.0090, 0.0106);

float dot_at(vec2 p, vec2 middle_, vec2 size, float edge) {
	return 1.0 - smoothstep(1.0 - edge, 1.0 + edge, length((p - middle_) / size));
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	vec2 p = (UV - (UV2.y > 0.5 ? look.zw : look.xy)) / SIZE;
	float r = length(p);
	float blur = clamp(fwidth(r) * 1.2, 0.015, 0.5);
	vec3 iris = mix(middle.rgb, dark.rgb, smoothstep(-0.25, 0.75, p.y));
	iris = mix(iris, bright.rgb, dot_at(p, vec2(0.0, -0.62), vec2(0.62, 0.42), 0.55) * 0.85);
	float ray = 0.5 + 0.5 * sin(atan(p.y, p.x) * 22.0);
	iris *= 1.0 + 0.10 * (ray - 0.5) * smoothstep(0.4, 0.7, r);
	iris = mix(iris, dark.rgb * 0.35, smoothstep(0.80 - blur, 0.90 + blur, r));
	iris = mix(iris, dark.rgb * 0.22, dot_at(p, vec2(0.0, 0.02), vec2(0.36, 0.38) * wide, 0.10 + blur));
	vec3 all = mix(iris, white.rgb, smoothstep(1.0 - blur, 1.0 + blur, r));
	// the lid's shade lies over white and iris
	float shaded = 1.0 - smoothstep(0.0026, 0.0054, UV2.x);
	all *= mix(vec3(1.0), vec3(0.60, 0.56, 0.68), shaded);
	float shine = max(dot_at(p, vec2(-0.34, 0.40), vec2(0.27, 0.24), 0.10 + blur), 0.75 * dot_at(p, vec2(0.36, -0.42), vec2(0.13, 0.12), 0.15 + blur));
	ALBEDO = mix(all, vec3(1.0), shine);
	painted = 1.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.4;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	AO = open_air(at);
	sky_here = sky_known ? sky_at(at) : 1.0;
	LIGHT_VERTEX = VERTEX + NORMAL * 0.09;
}
