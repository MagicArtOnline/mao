// The colour of the world while one thing is read: grey, a little darker and colder, with its light and depth left in it.
// mao_drain (0..1) is how far the whole picture has gone; grey_world.gd sets it. See-through things are not in the picture that
// grey_world.gdshader turns grey, so each of them asks here for its own colour.
global uniform float mao_drain;
// what magic holds on to: its traces stay faintly visible
const float MAGIC_KEEP = 0.45;
const vec3 DEAD_TINT = vec3(0.90, 0.985, 1.09);
const float DEAD_LIGHT = 0.84;

vec3 dead(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722)) * DEAD_TINT * DEAD_LIGHT;
}

// keep: how much of its colour it holds on to. Magic keeps some, everything else nothing.
vec3 drained(vec3 c, float keep) {
	return mix(c, dead(c), mao_drain * (1.0 - keep));
}
