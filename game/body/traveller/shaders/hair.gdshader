shader_type spatial;
#define SOFT 0.10
#define SHADE vec3(0.21, 0.16, 0.12)
#define EDGE vec3(0.05, 0.015, 0.0)
#define RIM 0.8
#define LIT 0.78
#include "drawn_light.gdshaderinc"
uniform vec4 sheen : source_color = vec4(0.70, 0.50, 0.36, 1.0);
varying vec3 grown;  // in the head's own space

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(fract(sin(i * 12.9898) * 43758.5453), fract(sin((i + 1.0) * 12.9898) * 43758.5453), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	grown = NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	vec3 base = lin(COLOR.rgb);
	// strands: lines along the lock, in two widths
	float across = UV.x * 26.0 + UV2.x * 40.0 + 0.8 * sin(UV.y * 5.0 + UV2.x * 30.0);
	float strands = 0.6 * noise(across) + 0.4 * noise(across * 2.7 + 9.0);
	float near = clamp(1.3 - fwidth(across) * 0.9, 0.0, 1.0);
	base *= 1.0 + (strands - 0.5) * 0.55 * near;
	// a painted ring of light round the crown, frayed by the strands; it slides a little with the look
	float view_up = (INV_VIEW_MATRIX * vec4(normalize(VIEW), 0.0)).y;
	float fray = (strands - 0.5) * 0.30 * near + 0.06 * abs(UV.x - 0.5);
	float at = normalize(grown).y - view_up * 0.25;
	float ring = smoothstep(0.46 + fray, 0.56 + fray, at) * (1.0 - smoothstep(0.62 + fray, 0.74 + fray, at));
	ALBEDO = mix(base, sheen.rgb, ring * 0.42 * smoothstep(0.0, 0.2, UV.y) * COLOR.a);
	painted = COLOR.a;
	ROUGHNESS = 1.0;
	SPECULAR = 0.4;
	vec3 place = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	AO = open_air(place) * mix(0.45, 1.0, painted);
	// one lock throws no shadow on the next: that would only be noise
	LIGHT_VERTEX = VERTEX + NORMAL * 0.05;
	sky_here = sky_known ? sky_at(place) : 1.0;
}
