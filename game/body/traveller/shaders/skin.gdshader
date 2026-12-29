shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
#define SOFT 0.07
#define SHADE vec3(0.30, 0.17, 0.16)
#define EDGE vec3(0.10, 0.012, 0.0)
#define RIM 0.22
#define LIT 0.78
#include "drawn_light.gdshaderinc"
// Shadows are looked up this far in front of the skin: nose, fringe and lashes throw none on the face, trees and walls still do.
uniform float before = 0.09;

void fragment() {
	// nose and brow throw no shade on the face; hair, collar and hands do
	if (IN_SHADOW_PASS && UV2.x > 0.5) discard;
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	// from aside, the dark inside of an open mouth is seen from behind; of nothing else is the back shown
	if (!FRONT_FACING && COLOR.g > 0.2) discard;
	ALBEDO = lin(COLOR.rgb);
	painted = COLOR.a;
	ROUGHNESS = 1.0;
	SPECULAR = 0.4;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	AO = open_air(at) * mix(0.62, 1.0, painted);
	sky_here = sky_known ? sky_at(at) : 1.0;
	LIGHT_VERTEX = VERTEX + NORMAL * before;
}
