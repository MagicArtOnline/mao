// What the game asks of every material of a character: fading by dots when the camera comes close, and less ambient light where little
// sky is seen (look/station/sky_light.gd). The creator and the picture taker leave both alone.
#include "res://look/station/shaders/sky_light.gdshaderinc"
uniform bool sky_known = false;
uniform float seen = 1.0;

// An even pattern of 16 steps, so that fading needs no blending and no sorting. The shadow stays whole.
bool faded_out(vec2 pixel) {
	const int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	ivec2 p = ivec2(mod(pixel, 4.0));
	return seen <= (float(order[p.y * 4 + p.x]) + 0.5) / 16.0;
}

// For AO; at is a place in the world.
float open_air(vec3 at) {
	return sky_known ? sky_ambient(sky_at(at)) : 1.0;
}
