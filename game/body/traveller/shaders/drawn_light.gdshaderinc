// How light falls on the traveller: in two soft steps with coloured shade, whatever light it is. The materials say with
// #define, before they include this: SOFT (half the width of a step's edge), SHADE (colour of the light left on the side turned away),
// EDGE (colour of a thin band where light ends), RIM (strength of the light round the outline), LIT (share of a light on the bright side).
#include "in_world.gdshaderinc"
#ifndef SOFT
#define SOFT 0.09
#endif
#ifndef SHADE
#define SHADE vec3(0.13, 0.15, 0.22)
#endif
#ifndef EDGE
#define EDGE vec3(0.0)
#endif
#ifndef RIM
#define RIM 0.35
#endif
#ifndef LIT
#define LIT 0.92
#endif
varying float painted;  // 1 open .. 0 always in shade, as drawn on the mesh
varying float sky_here;
#ifdef GLOSS
varying float gloss;  // 0 cloth, 0.5 leather, 1 metal
#endif

vec3 lin(vec3 c) {
	if (OUTPUT_IS_SRGB) return c;  // Compatibility has done it already
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void light() {
	float turned = dot(NORMAL, LIGHT);
	vec3 power = LIGHT_COLOR * ATTENUATION / PI;
	if (LIGHT_IS_DIRECTIONAL && SPECULAR_AMOUNT == 0.0) {  // the open sky (sky_light.gdshaderinc)
		// it draws the folds where no sun comes, and a soft line round him against dark ground
		DIFFUSE_LIGHT += power * 1.7 * smoothstep(-0.45, 0.85, turned) * mix(0.5, 1.0, painted) * sky_here;
		float round_ = smoothstep(0.55, 0.95, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		SPECULAR_LIGHT += power * RIM * 0.5 * round_ * mix(ALBEDO, vec3(0.5), 0.15) * sky_here;
	} else {
		float at = turned - (1.0 - painted) * 1.1;
		float lit = smoothstep(-SOFT, SOFT, at - 0.04);
		DIFFUSE_LIGHT += power * lit * LIT * mix(0.78, 1.0, smoothstep(0.1, 0.8, at));
		// the sun colours a thrown shadow like the side turned away, as far as open sky reaches
		vec3 around = LIGHT_IS_DIRECTIONAL ? LIGHT_COLOR / PI * max(ATTENUATION, mix(1.0, 0.6, lit) * sky_here) : power;
		DIFFUSE_LIGHT += around * (1.0 - lit * ATTENUATION) * SHADE * smoothstep(-1.2, 0.0, at);
		DIFFUSE_LIGHT += power * EDGE * 4.0 * lit * (1.0 - lit);
		float outline = smoothstep(0.62, 0.90, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		SPECULAR_LIGHT += power * RIM * outline * smoothstep(-0.25, 0.35, turned) * mix(ALBEDO, vec3(0.5), 0.12);
#ifdef GLOSS
		float shine = dot(NORMAL, normalize(LIGHT + VIEW));
		SPECULAR_LIGHT += power * lit * mix(ALBEDO * 0.8, ALBEDO * 2.2, step(0.75, gloss)) * step(0.2, gloss) * smoothstep(0.88, 0.99, shine);
#endif
	}
}
