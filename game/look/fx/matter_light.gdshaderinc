// Light on loose matter (dust, vapour): Godot's own wrapped diffuse, except that in a dug or closed place the sky gives less, as on the
// ground there. It takes no shadows (that would cost too much for so little), so the sun fades with the sky as well. A look that knows how much sky a place sees hands it over with fx_stage.gd give(); without that it is open sky.
#include "res://look/station/shaders/sky_light.gdshaderinc"
uniform bool sky_known = false;
varying flat float matter_sky;

float matter_sky_at(vec3 at) {
	return sky_known ? sky_at(at) : 1.0;
}

void light() {
	float wrap = max(dot(NORMAL, LIGHT) + ROUGHNESS, 0.0) / ((1.0 + ROUGHNESS) * (1.0 + ROUGHNESS));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? matter_sky : 1.0) * wrap / PI;
}
