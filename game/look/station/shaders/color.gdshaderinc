// A colour picked as sRGB, brought into the space this renderer lights in. Forward+ lights in linear values. Compatibility
// (without HDR 2D) lights the sRGB values as they are, so converting there would crush every dark colour to black.
vec3 lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}
