// The moving face, shared by skin and hair. Every muscle group is a list of moves of the head's points, kept in two pictures: a
// point has the same number on every person (view/LivingFace.cs). All sums are made on the resting head, then turned with it.
const int FACE_WIDE = 2048;
const int FACE_ACTS = 24;
uniform sampler2D face_moves : filter_nearest, repeat_disable; // metres
uniform sampler2D face_turns : filter_nearest, repeat_disable; // change of the normal, halved, round 0.5
uniform int face_rows = 1;
uniform int face_act_count = 0;
uniform vec4 face_acts[24]; // muscle group, strength, 1 for a blink
uniform mat4 head_now = mat4(1.0); // from the resting head to the present one
uniform mat4 head_back = mat4(1.0);
uniform vec4 eye_ball[2]; // on the resting head: centre, radius
uniform vec3 eye_front[2]; // where they look, on the resting head

vec3 face_move(int point, float blink_share) {
	vec3 sum = vec3(0.0);
	ivec2 at = ivec2(point % FACE_WIDE, point / FACE_WIDE);
	for (int i = 0; i < face_act_count; i++) {
		float much = face_acts[i].y * mix(1.0, blink_share, face_acts[i].z);
		sum += texelFetch(face_moves, at + ivec2(0, int(face_acts[i].x) * face_rows), 0).xyz * much;
	}
	return sum;
}

vec3 face_turn(int point) {
	vec3 sum = vec3(0.0);
	ivec2 at = ivec2(point % FACE_WIDE, point / FACE_WIDE);
	for (int i = 0; i < face_act_count; i++)
		sum += (texelFetch(face_turns, at + ivec2(0, int(face_acts[i].x) * face_rows), 0).xyz * 255.0 / 127.0 - 1.0) * 2.0 * face_acts[i].y;
	return sum;
}

int eye_at(vec3 rest) { return rest.x > 0.0 ? 0 : 1; }

// A lid slides over the eye: moves are straight lines, the eye is round and its front is raised.
vec3 over_eye(vec3 rest, vec3 moved) {
	vec4 ball = eye_ball[eye_at(rest)];
	float before = distance(rest, ball.xyz) - ball.w;
	if (before > ball.w * 0.40) return moved;
	vec3 out_ = moved - ball.xyz;
	float now = length(out_), ahead = dot(out_ / now, eye_front[eye_at(rest)]);
	float raised = ahead > 0.0 ? 0.055 * pow(max(0.0, 1.0 - (1.0 - ahead * ahead) / 0.27), 1.2) : 0.0;
	return ball.xyz + out_ / now * max(now, ball.w * (1.0 + raised) + min(before, 0.0010));
}
