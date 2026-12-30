shader_type spatial;
#define SOFT 0.11
#define SHADE vec3(0.11, 0.13, 0.18)
#define RIM 1.1
#define GLOSS
#include "drawn_light.gdshaderinc"
// Lines of a map, sewn into mantle and coat where UV2.y asks for them.
// The folds and seams drawn by art/traveller/patches.py: how the surface leans, painted shade, how light the cloth is.
uniform sampler2D folds : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
const float STEEPEST = 1.6;
varying vec2 spot;

uniform vec4 thread : source_color = vec4(0.50, 0.64, 0.58, 1.0);

float hills(vec2 p) {
	return sin(p.x * 13.0 + 1.7 * sin(p.y * 9.0)) + 0.8 * sin(p.y * 17.0 + 1.3 * sin(p.x * 11.0 + 2.0)) + 0.5 * sin((p.x + p.y) * 23.0);
}

void vertex() {
	spot = CUSTOM0.xy;
}

// The normal of a surface that rises by lean for each metre of UV.
vec3 leaning(vec3 normal, vec3 at, vec2 metres, vec2 lean) {
	vec3 px = dFdx(at), py = dFdy(at);
	vec3 rx = cross(py, normal), ry = cross(normal, px);
	float area = dot(px, rx);
	vec3 rise = sign(area) * (dot(lean, dFdx(metres)) * rx + dot(lean, dFdy(metres)) * ry);
	return normalize(abs(area) * normal - rise);
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	vec3 base = lin(COLOR.rgb);
	float height = hills(UV) * 1.6;
	float slope = max(fwidth(height), 0.0001);
	float line = 1.0 - smoothstep(0.7, 1.5, abs(fract(height) - 0.5) / slope * 0.9);
	line *= clamp(1.0 - slope * 1.6, 0.0, 1.0);  // far away they would only flicker
	base = mix(base, thread.rgb, line * UV2.y * 0.55);
	vec4 drawn = texture(folds, spot);
	base *= 1.0 + (drawn.a - 0.502) * 0.7;
	vec2 lean = (drawn.rg - 0.502) * 2.0 * STEEPEST;
	// twill: slanting ribs of thread, 3 mm from one to the next, only seen from near
	float rib = (UV.x + UV.y) * 2094.0, across = (UV.x - UV.y) * 2094.0;
	float near = clamp(1.0 - fwidth(rib) * 0.55, 0.0, 1.0) * step(UV2.x, 0.1);
	base *= 1.0 + near * (0.09 * sin(rib) + 0.04 * sin(across));
	lean += near * 0.10 * cos(rib);
	NORMAL = leaning(NORMAL, VERTEX, UV, lean);
	ALBEDO = base;
	painted = COLOR.a * drawn.b;
	gloss = UV2.x;
	ROUGHNESS = 1.0;
	SPECULAR = 0.4;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	AO = open_air(at) * mix(0.42, 1.0, painted);
	AO_LIGHT_AFFECT = 0.25;
	sky_here = sky_known ? sky_at(at) : 1.0;
	// brass mirrors a drawn room: bright above, dark at the horizon, warm below
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float metal = step(0.75, UV2.x);
	float room = smoothstep(-0.05, 0.12, mirrored.y) * 0.75 + 0.35 * smoothstep(0.1, -0.5, mirrored.y);
	ALBEDO *= mix(1.0, 0.45 + 1.1 * room, metal);
}
