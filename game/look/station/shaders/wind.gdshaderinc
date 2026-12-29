// The one shared wind. wind.xy = direction (unit), wind.z = strength; station_paint.gd sets it on every material that has it,
// from the same constant the particles use, so grass, leaves, cloth, flame and smoke always agree.
uniform vec3 wind = vec3(0.93, 0.37, 1.0);

// A push of magic on its way over the ground (look/fx/push_fx.gd): (start x, z, metres run, strength), and its direction.
global uniform vec4 mao_blow;
global uniform vec2 mao_blow_way;

// How that front bends something here: hard as it passes, then it springs back.
vec2 blow_push(vec2 p) {
	if (mao_blow.w <= 0.0) return vec2(0.0);
	vec2 from = p - mao_blow.xy;
	float r = length(from);
	vec2 way = from / max(r, 0.01);
	float behind = mao_blow.z - r;
	float passing = smoothstep(-0.15, 0.10, behind) * exp(-max(behind, 0.0) * 0.9);
	return way * passing * smoothstep(0.45, 0.85, dot(way, mao_blow_way)) * mao_blow.w * 1.1;
}

// Somebody seated draws mana in (look/fx/mana_flow.gd): (x, z, metres, strength).
global uniform vec4 mao_draw;

// Blades lean towards them with every breath in, most at arm's length.
vec2 draw_push(vec2 p) {
	if (mao_draw.w <= 0.0) return vec2(0.0);
	vec2 way = mao_draw.xy - p;
	float r = length(way);
	return way / max(r, 0.01) * smoothstep(mao_draw.z, mao_draw.z * 0.3, r) * smoothstep(0.15, 0.7, r) * mao_draw.w * 0.75;
}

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
	return (wind.xy * (0.10 + 0.42 * g + flutter) * wind.z + blow_push(p) + draw_push(p)) * reach;
}
