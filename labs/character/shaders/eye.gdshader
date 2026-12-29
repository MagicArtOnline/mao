shader_type spatial;
#include "common.gdshaderinc"
// The eye. UV = place on the front in eye radii, UV2.x = 0 left, 1 right, CUSTOM0.xyz = direction from
// its centre. The edges of the lids come as curves, new for every picture, because both eye and lids move. The iris is a shallow bowl under a clear front: the view is bent at the front and followed down to it.
uniform bool first_person = false;
uniform vec3 iris_left : source_color = vec3(0.35, 0.22, 0.12);
uniform vec3 iris_right : source_color = vec3(0.35, 0.22, 0.12);
uniform vec3 inner_left : source_color = vec3(0.45, 0.30, 0.15);
uniform vec3 inner_right : source_color = vec3(0.45, 0.30, 0.15);
uniform int pattern = 0;
uniform float ring = 0.5;
uniform float pupil = 0.36;
uniform float age = 0.1;
const float IRIS = 0.475;
const int STEPS = 9;
uniform vec4 lid_edges[9]; // across the eye from -1 to 1: height of the left upper, left lower, right upper, right lower edge, in eye radii
uniform mat4 eye_in_head[2];
uniform mat4 eye_now[2];
varying vec3 way;

void vertex() {
	way = CUSTOM0.xyz;
}

void fragment() {
	if (first_person) discard;
	bool right = UV2.x > 0.5;
	vec3 seen = mat3(eye_in_head[right ? 1 : 0]) * way;
	float step_ = clamp((seen.x + 1.0) * 0.5 * float(STEPS - 1), 0.0, float(STEPS - 1) - 0.001), part = fract(step_);
	vec4 edges = mix(lid_edges[int(step_)], lid_edges[int(step_) + 1], part);
	float below_upper = (right ? edges.z : edges.x) - seen.y, above_lower = seen.y - (right ? edges.w : edges.y);
	mat3 turned = mat3(MODEL_MATRIX) * mat3(eye_now[right ? 1 : 0]);
	vec3 side_x = normalize(turned[0]), side_y = normalize(turned[1]), front = normalize(turned[2]);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), into = refract(normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz), n, 1.0 / 1.336);
	float r0 = length(UV);
	float depth = 0.23 * (1.0 - smoothstep(0.10, IRIS * 1.04, r0)); // the bowl is deepest at the pupil
	vec2 q = UV + vec2(dot(into, side_x), dot(into, side_y)) / max(0.35, -dot(into, front)) * depth;
	float r = length(q) / IRIS, a = atan(q.y, q.x);
	vec3 base = (right ? iris_right : iris_left), inner = (right ? inner_right : inner_left);
	float turn = right ? 5.0 : 0.0;
	vec2 dir = vec2(cos(a), sin(a));
	float rays = noise3(vec3(dir * 15.0, r * 1.4 + turn)) * 0.5 + noise3(vec3(dir * 34.0, r * 2.2 + turn)) * 0.35 + noise3(vec3(dir * 70.0, r * 3.0 + turn)) * 0.15;
	float thread = smoothstep(0.34, 0.70, rays);
	float wave = rays;
	if (pattern == 1) wave = 0.5 + 0.5 * cos(a * 9.0 + 2.0 * noise3(vec3(dir * 3.0, turn)));
	else if (pattern == 2) wave = 0.5 + 0.5 * cos(r * 24.0 + 3.0 * noise3(vec3(dir * 4.0, turn)));
	else if (pattern == 3) wave = smoothstep(0.62, 0.70, noise3(vec3(q * 30.0, turn)));
	vec3 iris = base * mix(0.45, 1.45, thread);
	float collar = 1.0 - smoothstep(0.42, 0.68, r + (wave - 0.5) * (pattern == 1 ? 0.34 : 0.18));
	iris = mix(iris, inner * mix(0.70, 1.45, thread), collar * 0.8);
	if (pattern >= 2) iris = mix(iris, inner * 1.15, (pattern == 2 ? wave * 0.35 : wave * 0.7) * (1.0 - collar));
	iris *= 1.0 - (0.45 + 0.50 * ring) * smoothstep(0.70, 1.0, r);
	// light that enters above gathers on the far side of the bowl
	iris *= mix(1.75, 0.60, smoothstep(-0.75, 0.55, (q.y + 0.25 * q.x) / IRIS));
	float hole = 1.0 - smoothstep(pupil - 0.05, pupil + 0.035, r + (thread - 0.5) * 0.02);
	iris = mix(iris, vec3(0.003), hole);

	vec3 white = lin(mix(vec3(0.82, 0.785, 0.755), vec3(0.77, 0.71, 0.63), age));
	float out_ = smoothstep(0.50, 1.0, abs(UV.x));
	float vein = smoothstep(0.84, 0.96, 1.0 - abs(noise3(vec3(UV * vec2(8.0, 24.0), turn)) - 0.5) * 2.0) * out_;
	white = mix(white, white * vec3(1.0, 0.66, 0.60), vein * 0.40 + 0.38 * out_);
	white = mix(white, white * vec3(1.0, 0.62, 0.55), 0.55 * (1.0 - smoothstep(0.0, 0.14, above_lower)));
	float edge = smoothstep(0.90, 1.08, r + (noise3(vec3(dir * 6.0, 2.0)) - 0.5) * 0.06);
	vec3 c = mix(iris, white, edge);

	// the small red flesh in the corner beside the nose
	float corner = smoothstep(0.60, 0.80, right ? seen.x : -seen.x) * (1.0 - smoothstep(0.02, 0.16, min(below_upper, above_lower)) * 0.5);
	c = mix(c, lin(vec3(0.74, 0.42, 0.38)), corner * 0.85);

	// the lids and lashes stand over the eye: a dark contact below the upper one, a soft one all round, and the ball turns away
	float shut = (1.0 - smoothstep(0.0, 0.30, below_upper)) * 0.62 + (1.0 - smoothstep(0.0, 0.07, below_upper)) * 0.30;
	float low = (1.0 - smoothstep(0.0, 0.10, above_lower)) * 0.28;
	float open = clamp(1.0 - shut - low, 0.05, 1.0) * mix(0.50, 1.0, smoothstep(1.0, 0.45, abs(seen.x)));
	// the line of tears on the lower lid: bright because it is a small lying mirror
	float wet = smoothstep(0.075, 0.045, above_lower) * smoothstep(0.0, 0.02, above_lower);
	ALBEDO = c * open;
	AO = open;
	AO_LIGHT_AFFECT = 0.6;
	NORMAL = normalize(NORMAL + wet * (VIEW_MATRIX * vec4(side_y, 0.0)).xyz * 0.8);
	ROUGHNESS = mix(0.08, 0.16, edge);
	SPECULAR = 0.5 * smoothstep(0.02, 0.14, below_upper);
}
