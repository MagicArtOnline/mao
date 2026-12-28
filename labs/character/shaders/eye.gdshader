shader_type spatial;
#include "common.gdshaderinc"
// The eye. UV = place on the front in eye radii, UV2.x = 0 left, 1 right. The iris lies under a clear front, so it is
// looked up a little deeper along the view: that gives it depth when the head turns.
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

void fragment() {
	if (first_person) discard;
	bool right = UV2.x > 0.5;
	vec3 into = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 side_x = normalize((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz), side_y = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float r0 = length(UV);
	float depth = 0.16 * (1.0 - smoothstep(0.2, IRIS, r0));
	vec2 q = UV + vec2(dot(into, side_x), dot(into, side_y)) * depth;
	float r = length(q) / IRIS, a = atan(q.y, q.x);
	vec3 base = (right ? iris_right : iris_left), inner = (right ? inner_right : inner_left);
	float turn = right ? 5.0 : 0.0;
	vec2 dir = vec2(cos(a), sin(a));
	float rays = noise3(vec3(dir * 17.0, r * 1.6 + turn)) * 0.6 + noise3(vec3(dir * 38.0, r * 2.4 + turn)) * 0.4;
	float wave = 0.5;
	if (pattern == 1) wave = 0.5 + 0.5 * cos(a * 9.0 + 2.0 * noise3(vec3(dir * 3.0, turn)));
	else if (pattern == 2) wave = 0.5 + 0.5 * cos(r * 24.0 + 3.0 * noise3(vec3(dir * 4.0, turn)));
	else if (pattern == 3) wave = smoothstep(0.62, 0.70, noise3(vec3(q * 30.0, turn)));
	else wave = rays;
	vec3 iris = mix(base * 0.62, base * 1.35, rays);
	float collar = 1.0 - smoothstep(0.42, 0.66, r + (wave - 0.5) * (pattern == 1 ? 0.34 : 0.16));
	iris = mix(iris, inner * mix(0.8, 1.4, rays), collar * 0.8);
	if (pattern >= 2) iris = mix(iris, inner * 1.15, (pattern == 2 ? wave * 0.35 : wave * 0.7) * (1.0 - collar));
	iris *= 1.0 - (0.35 + 0.55 * ring) * smoothstep(0.72, 1.0, r);
	iris *= mix(1.25, 0.72, smoothstep(-0.6, 0.6, q.y / IRIS)); // light from above gathers at the bottom
	float hole = 1.0 - smoothstep(pupil - 0.045, pupil + 0.03, r);
	iris = mix(iris, vec3(0.004), hole);
	vec3 white = lin(mix(vec3(0.78, 0.755, 0.73), vec3(0.73, 0.685, 0.62), age));
	float vein = smoothstep(0.80, 0.93, 1.0 - abs(noise3(vec3(UV * vec2(9.0, 26.0), turn)) - 0.5) * 2.0) * smoothstep(0.5, 1.0, abs(UV.x));
	white = mix(white, white * vec3(1.0, 0.72, 0.68), vein * 0.35 + 0.22 * smoothstep(0.55, 1.0, abs(UV.x)));
	float edge = smoothstep(0.93, 1.06, r + (noise3(vec3(dir * 6.0, 2.0)) - 0.5) * 0.05);
	vec3 c = mix(iris, white, edge);
	// shade of the upper lid and the lashes
	c *= mix(0.42, 1.0, smoothstep(0.50, 0.02, UV.y)) * mix(0.75, 1.0, smoothstep(0.95, 0.55, abs(UV.x)));
	ALBEDO = c;
	ROUGHNESS = mix(0.13, 0.2, edge);
	SPECULAR = 0.6;
}
