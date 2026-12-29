// The fire of a hot thing: a few tongues, each a soft body of rising noise, that overlap into one flame. Instance transform: origin = foot,
// x.x width, y.y height; INSTANCE_CUSTOM.x = seed, y = how strong this tongue is now.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "surface.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;
uniform float strength = 0.0;
uniform float gain = 1.0;
uniform vec3 lean = vec3(0.0);   // metres the tip is carried away: air and the object's own motion
varying flat float seed;
varying flat float power;
varying vec3 world;

void vertex() {
	seed = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y * strength;
	vec3 foot = MODEL_MATRIX[3].xyz;
	float wide = MODEL_MATRIX[0].x;
	float tall = MODEL_MATRIX[1].y * (0.55 + 0.45 * power) * (0.85 + 0.15 * sin(now * 5.3 + seed * 40.0));
	vec3 to_eye = CAMERA_POSITION_WORLD - foot;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(0.00001, 0.0, 0.0));
	float t = 1.0 - UV.y;
	world = foot + right * VERTEX.x * 2.0 * wide + vec3(0.0, (t - 0.12) * tall, 0.0) + lean * t * t;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float rise = now * 1.15;
	float n = texture(noise_tex, vec2(p.x * 0.20 + seed * 7.0, p.y * 0.34 - rise * 0.62 + seed * 3.0)).r - 0.5;
	float fine = texture(noise_tex, vec2(p.x * 0.55 - seed * 5.0, p.y * 0.62 - rise)).r - 0.5;
	// a drop that is wide low down and licks to one side higher up
	float x = p.x + (n * 1.7 + sin(now * 3.1 + seed * 30.0 + p.y * 4.0) * 0.12) * p.y;
	float body = 0.62 * sqrt(clamp(p.y * 5.0, 0.0, 1.0)) * pow(clamp(1.0 - p.y, 0.0, 1.0), 0.75);
	float f = 1.0 - smoothstep(0.0, 1.0, abs(x) / max(body, 0.01) + (fine * 1.7 + n) * (0.35 + p.y));
	f *= smoothstep(0.0, 0.10, p.y) * smoothstep(1.0, 0.80, abs(p.x)) * power;
	// melts into whatever it stands in
	vec3 behind = surface_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	f *= smoothstep(0.0, 0.07, distance(CAMERA_POSITION_WORLD, behind) - distance(CAMERA_POSITION_WORLD, world));
	float heat = f * (1.25 - p.y * 0.8);
	vec3 c = mix(vec3(0.55, 0.035, 0.004), vec3(1.0, 0.22, 0.02), smoothstep(0.05, 0.40, heat));
	c = mix(c, vec3(1.0, 0.50, 0.10), smoothstep(0.35, 0.70, heat));
	c = mix(c, vec3(1.0, 0.82, 0.48), smoothstep(0.70, 1.05, heat));
	float a = smoothstep(0.0, 0.45, f);
	ALBEDO = drained(c * a * gain * (0.75 + 0.7 * heat), MAGIC_KEEP);
	ALPHA = a * 0.62;
}
