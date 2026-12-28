// The one shared wind. wind.xy = direction (unit), wind.z = strength; station_paint.gd sets it on every material that has it,
// from the same constant the particles use, so grass, leaves, cloth, flame and smoke always agree.
uniform vec3 wind = vec3(0.93, 0.37, 1.0);

// 0..1 gust value: long waves that travel with the wind, broken up across it.
float gust(vec2 p, float t) {
	float along = dot(p, wind.xy);
	float across = dot(p, vec2(-wind.y, wind.x));
	float a = sin(along * 0.42 - t * 1.7 + sin(across * 0.23 + t * 0.21) * 1.6);
	float b = sin(along * 0.95 - t * 2.6 + across * 0.31);
	return clamp(0.5 + 0.36 * a + 0.16 * b, 0.0, 1.0);
}

// Horizontal push in metres at the tip of something `reach` metres tall.
vec2 wind_push(vec2 p, float t, float reach) {
	float g = gust(p, t);
	float flutter = sin(t * 7.0 + p.x * 5.1 + p.y * 4.3) * 0.06;
	return wind.xy * (0.10 + 0.42 * g + flutter) * reach * wind.z;
}
