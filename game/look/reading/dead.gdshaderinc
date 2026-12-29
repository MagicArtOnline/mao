// The colour of the world while one thing is read: grey, a little darker and colder, with its light and depth left in it.
// mao_drain (0..1) is how far the whole picture has gone; grey_world.gd sets it. See-through things are not in the picture that
// grey_world.gdshader turns grey, so each of them asks here for its own colour.
global uniform float mao_drain;
// what magic holds on to: its traces stay faintly visible
const float MAGIC_KEEP = 0.45;
const float DEAD_LIGHT = 0.84;
// how much of that is given back where it is dark already, so that a tunnel stays a place and does not turn black
// The renderers treat the darkest tones differently, so each has its own amount and its own cold.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float DARK_LIFT = 1.0;
const vec3 DEAD_TINT = vec3(0.90, 0.985, 1.09);
#else
const float DARK_LIFT = 0.2;
const vec3 DEAD_TINT = vec3(0.84, 0.985, 1.20);
#endif
// how much more a bright place loses than a dim one: a sunny morning has to die as well
const float BRIGHT_LOSS = 0.45;

vec3 dead(vec3 c) {
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return light * DEAD_TINT * DEAD_LIGHT * (1.0 + DARK_LIFT / (1.0 + light * 60.0)) / (1.0 + light * BRIGHT_LOSS);
}

// keep: how much of its colour it holds on to. Magic keeps some, everything else nothing.
vec3 drained(vec3 c, float keep) {
	return mix(c, dead(c), mao_drain * (1.0 - keep));
}
