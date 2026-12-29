// White frost on the ground in an exact circle: short needles that point to the middle, in patches with the ground between them, and thin
// light in it that swells slowly. From above, as the third-person camera sees it, it has to read as frost that lies on earth, not as a sheet.
// The mesh lies on the ground; it is drawn a little nearer to the viewer so that the two never fight. UV = metres from the middle.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// how much brighter ice is than the ground under it
const float ICE_LIGHT = 3.2;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
uniform float radius = 5.2;
uniform float glow = 1.0;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at -= normalize(at) * min(0.10, length(at) * 0.02);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x) / TAU;
	float cloud = texture(noise_tex, UV * 0.11 + 0.3).r;
	float grain = texture(noise_tex, UV * 0.9).r;
	// needles: noise pulled out along the way to the middle, short ones; whole turns, so there is no seam
	float needles = texture(noise_tex, vec2(a * 14.0, r * 0.55 + 0.2)).r * 0.55 + texture(noise_tex, vec2(a * 37.0, r * 1.1 + 0.7)).r * 0.45;
	float inner = 1.0 - r / radius;
	float edge = smoothstep(radius, radius - 0.05, r);
	float rim = smoothstep(radius - 0.35, radius - 0.04, r);
	float cover = clamp(0.36 + 1.5 * (cloud - 0.5) + 0.9 * (needles - 0.5) + 0.7 * (grain - 0.5) + 0.22 * rim + 0.12 * inner, 0.0, 1.0);
	vec3 ice = mix(vec3(0.15, 0.185, 0.24), vec3(0.36, 0.42, 0.50), smoothstep(0.35, 0.85, needles * 0.6 + grain * 0.5));
	// While a thing is read the evening's own colour must not come back through the light on the ice. So the light is turned off with the
	// colour, and the ice is as bright as the ground behind it says, softened so that nothing of the ground is seen in it.
	ALBEDO = ice * (1.0 - mao_drain);
	float lit = dot(textureLod(screen_tex, SCREEN_UV, 5.0).rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 drawn = dead(ice * lit * ICE_LIGHT) * mao_drain;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25 * (1.0 - mao_drain);
	// cracks of light between the needles, strongest by the shard
	float crack = 1.0 - smoothstep(0.0, 0.045, abs(texture(noise_tex, UV * 0.17 + 0.61).r - 0.5));
	EMISSION = drawn + drained(mix(deep.rgb, mana.rgb, 0.6) * crack * pow(max(inner, 0.0), 1.4) * 0.6 * glow, MAGIC_KEEP);
	ALPHA = edge * 0.85 * smoothstep(0.12, 0.75, cover);
}
