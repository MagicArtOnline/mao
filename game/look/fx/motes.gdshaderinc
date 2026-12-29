// Motion of one mote, shared by dust and sparks. The instance transform holds parameters, not a pose: see motes.gd.
uniform float now = 0.0;
varying flat float age01;
varying flat float mote_seed;

// m: velocity, (birth, life, size), (pull, drag, seed), origin. info: x = metres down to the ground (below 0: no ground in its way),
// z = how much of its fall a piece keeps when it bounces.
vec3 mote_position(mat4 m, vec4 info, float age) {
	vec3 velocity = m[0].xyz;
	float pull = m[2].x;
	float drag = max(m[2].y, 0.01);
	float slowed = (1.0 - exp(-drag * age)) / drag;
	if (info.x < 0.0 || pull > -0.5) return m[3].xyz + velocity * slowed + vec3(0.0, 0.5 * pull * age * age, 0.0);
	// a thrown piece: it falls, hits the ground, and hops lower each time
	float g = -pull;
	float height = 0.0;
	float up = velocity.y;
	float left = age;
	for (int i = 0; i < 3; i++) {
		float lands = (up + sqrt(max(up * up + 2.0 * g * (height + info.x), 0.0))) / g;
		if (left < lands) { height += up * left - 0.5 * g * left * left; left = -1.0; break; }
		left -= lands;
		height = -info.x;
		up = info.z * (g * lands - up);
	}
	return m[3].xyz + vec3(velocity.x * slowed, height, velocity.z * slowed);
}
