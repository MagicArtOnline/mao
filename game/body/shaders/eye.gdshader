shader_type spatial;
#include "common.gdshaderinc"
#include "in_world.gdshaderinc"
// The eye. UV = place on the front in eye radii, UV2.x = 0 left, 1 right, CUSTOM0.xyz = direction from
// its centre. The edges of the lids come as curves, new for every picture, because both eye and lids move. The iris is a shallow bowl under a clear front: the view is bent at the front and followed down to it.
// picture (tools/character/skin/eye.py): threads, share of the inner colour and gaps of the iris; vessels of the white in alpha.
uniform sampler2D picture : filter_linear_mipmap, repeat_disable;
uniform bool first_person = false;
uniform vec3 iris_left : source_color = vec3(0.35, 0.22, 0.12);
uniform vec3 iris_right : source_color = vec3(0.35, 0.22, 0.12);
uniform vec3 inner_left : source_color = vec3(0.45, 0.30, 0.15);
uniform vec3 inner_right : source_color = vec3(0.45, 0.30, 0.15);
uniform int pattern = 0;
uniform float ring = 0.5;
uniform float pupil = 0.285;
uniform float age = 0.1;
const float IRIS = 0.475;
const int STEPS = 9;
uniform vec4 lid_edges[9]; // across the eye from -1 to 1: height of the left upper, left lower, right upper, right lower edge, in eye radii
uniform mat4 eye_in_head[2];
uniform mat4 eye_now[2];
varying vec3 way;
varying float open;
varying float clear_; // 1 on the clear front, 0 on the white

void vertex() {
	way = CUSTOM0.xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	if (first_person && !IN_SHADOW_PASS) discard;
	bool right = UV2.x > 0.5;
	vec3 ahead = mat3(eye_in_head[right ? 1 : 0]) * way;
	float step_ = clamp((ahead.x + 1.0) * 0.5 * float(STEPS - 1), 0.0, float(STEPS - 1) - 0.001), part = fract(step_);
	vec4 edges = mix(lid_edges[int(step_)], lid_edges[int(step_) + 1], part);
	float below_upper = (right ? edges.z : edges.x) - ahead.y, above_lower = ahead.y - (right ? edges.w : edges.y);
	mat3 turned = mat3(MODEL_MATRIX) * mat3(eye_now[right ? 1 : 0]);
	vec3 side_x = normalize(turned[0]), side_y = normalize(turned[1]), front = normalize(turned[2]);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), into = refract(normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz), n, 1.0 / 1.336);
	float r0 = length(UV);
	float depth = 0.23 * (1.0 - smoothstep(0.10, IRIS * 1.04, r0)); // the bowl is deepest at the pupil
	vec2 q = UV + vec2(dot(into, side_x), dot(into, side_y)) / max(0.35, -dot(into, front)) * depth;
	float r = length(q) / IRIS, a = atan(q.y, q.x);
	vec3 base = (right ? iris_right : iris_left), inner = (right ? inner_right : inner_left);
	float turn = right ? 2.4 : 0.0;
	vec2 dir = vec2(cos(a), sin(a)), spin = vec2(cos(turn), sin(turn));
	vec4 drawn = texture(picture, mat2(spin, vec2(-spin.y, spin.x)) * q / IRIS * vec2(0.5, -0.5) + 0.5);
	float thread = drawn.r, collar = drawn.g;
	float wave = thread;
	if (pattern == 1) wave = 0.5 + 0.5 * cos(a * 9.0 + 2.0 * noise3(vec3(dir * 3.0, turn)));
	else if (pattern == 2) wave = 0.5 + 0.5 * cos(r * 24.0 + 3.0 * noise3(vec3(dir * 4.0, turn)));
	else if (pattern == 3) wave = smoothstep(0.62, 0.70, noise3(vec3(q * 30.0, turn)));
	if (pattern == 1) collar = mix(collar, 1.0 - smoothstep(0.42, 0.68, r + (wave - 0.5) * 0.34), 0.7);
	vec3 iris = base * tint(vec3(mix(0.42, 1.50, thread)));
	iris = mix(iris, inner * tint(vec3(mix(0.50, 1.45, thread))), collar * 0.75);
	if (pattern >= 2) iris = mix(iris, inner * 1.15, (pattern == 2 ? wave * 0.35 : wave * 0.7) * (1.0 - collar));
	iris *= tint(vec3(1.0 - 0.55 * drawn.b));
	iris = mix(vec3(dot(iris, vec3(0.3, 0.6, 0.1))), iris, 0.80) * tint(vec3(0.80)); // threads are grey between the colour
	iris *= tint(vec3(1.0 - (0.40 + 0.45 * ring) * smoothstep(0.72, 1.0, r)));
	// light that enters above gathers on the far side of the bowl
	iris *= tint(vec3(mix(1.40, 0.50, smoothstep(-0.75, 0.55, (q.y + 0.25 * q.x) / IRIS))));
	// the pupil has a soft dark rim and is never cut out
	float hole = 1.0 - smoothstep(pupil - 0.045, pupil + 0.045, r + (thread - 0.5) * 0.03);
	iris *= tint(vec3(mix(0.55, 1.0, smoothstep(pupil, pupil + 0.16, r))));
	iris = mix(iris, vec3(0.003), hole);

	// the white is not white: ivory, greyer near the iris, pink and full of small vessels towards the corners
	vec3 white = lin(mix(vec3(0.735, 0.685, 0.650), vec3(0.700, 0.625, 0.535), age));
	float out_ = smoothstep(0.42, 0.98, length(UV * vec2(1.0, 0.9)));
	float vein = texture(picture, vec2(UV.x, -UV.y) * 0.5 + 0.5).a;
	white *= tint(pow(vec3(1.0, 0.70, 0.64), vec3(0.95 * out_ + vein * (1.3 + 0.8 * age))));
	white = mix(white, white * vec3(1.0, 0.62, 0.55), 0.60 * (1.0 - smoothstep(0.0, 0.16, above_lower)));
	white *= mix(vec3(0.80, 0.84, 0.90), vec3(1.0), smoothstep(1.0, 1.35, r)); // the dark iris shows through its edge
	float edge = smoothstep(0.86, 1.10, r + (noise3(vec3(dir * 6.0, 2.0)) - 0.5) * 0.07);
	vec3 c = mix(iris, white, edge);

	// the small red flesh in the corner beside the nose, wet and uneven
	float inwards = right ? ahead.x : -ahead.x;
	float corner = smoothstep(0.64, 0.80, inwards + 0.05 * noise3(way * 22.0));
	c = mix(c, lin(vec3(0.66, 0.36, 0.33)) * mix(0.75, 1.15, noise3(way * 40.0)), corner * 0.9);

	// the lids and lashes stand over the eye: a dark contact below the upper one, a wide soft shadow under it, a thin one along the
	// lower lid, and the ball turns away into both corners
	float upper = 0.50 * (1.0 - smoothstep(0.0, 0.46, below_upper)) + 0.42 * (1.0 - smoothstep(0.0, 0.10, below_upper));
	float low = 0.40 * (1.0 - smoothstep(0.0, 0.09, above_lower));
	open = clamp((1.0 - upper) * (1.0 - low), 0.04, 1.0) * mix(0.42, 1.0, smoothstep(0.98, 0.40, abs(ahead.x)));
	// the line of tears on the lower lid: a small lying mirror
	float wet = smoothstep(0.085, 0.045, above_lower) * smoothstep(-0.01, 0.02, above_lower);
	ALBEDO = c * tint(mix(vec3(open), vec3(sqrt(open), open, open), 0.25 * edge));
	AO = open;
	AO_LIGHT_AFFECT = 0.55;
	NORMAL = normalize(NORMAL + wet * (VIEW_MATRIX * vec4(side_y, 0.0)).xyz * 0.9);
	clear_ = 1.0 - edge;
	ROUGHNESS = mix(mix(0.09, 0.20, edge), 0.12, wet);
	SPECULAR = 0.5 * mix(smoothstep(0.0, 0.16, below_upper), 1.0, wet);
	AO *= open_air((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

// Light goes into the white and comes out softly; light on the clear front is bent down to the iris, which so stays lit when the
// light stands low beside the eye. The wet surface mirrors the lamp sharply and, weaker, the brightness round it.
void light() {
	float nl = dot(NORMAL, LIGHT), wrap = mix(0.18, 0.40, clear_);
	float soft = clamp((nl + wrap) / ((1.0 + wrap) * (1.0 + wrap)), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * soft * ATTENUATION;
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0), lit = clamp(nl, 0.0, 1.0), sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float rough = i == 0 ? ROUGHNESS : 0.42, a = rough * rough, a2 = a * a;
		float d = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0)), g = 0.25 / mix(max(lit * nv, 0.05), 1.0, a);
		sum += (i == 0 ? 0.75 : 0.35) * d * g;
	}
	float f = 0.025 + 0.975 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * min(sum * f, 6.0) * SPECULAR_AMOUNT;
	// the glint of life: real lamps and skies are large, and some bright edge of them is always mirrored in the upper half of the eye
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, bright = normalize(VIEW * 0.9 + LIGHT * 0.45 + up * 0.50);
	float mirrored = smoothstep(0.945, 0.985, dot(reflect(-VIEW, NORMAL), bright));
	SPECULAR_LIGHT += LIGHT_COLOR * mirrored * 0.055 * open * clear_ * mix(0.35, 1.0, ATTENUATION);
}
