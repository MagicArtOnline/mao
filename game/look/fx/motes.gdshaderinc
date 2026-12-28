// Motion of one mote, shared by dust and embers. The instance transform holds parameters, not a pose: see motes.gd.
uniform float now = 0.0;
varying flat float age01;
varying flat float mote_seed;

vec3 mote_position(mat4 m, float age) {
	vec3 velocity = m[0].xyz;
	float drag = max(m[2].y, 0.01);
	return m[3].xyz + velocity * (1.0 - exp(-drag * age)) / drag + vec3(0.0, 0.5 * m[2].x * age * age, 0.0);
}
