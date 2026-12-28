shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "wind.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 base : source_color = vec3(0.62, 0.36, 0.22);
uniform float cloth_length = 1.6;
void vertex() {
	// UV.x runs from the rope (0) to the free end (1); the cloth streams down the shared wind
	float t = UV.x;
	float g = gust(VERTEX.xz * 0.2, TIME);
	vec3 along = normalize(vec3(wind.x, -0.55 + 0.45 * g, wind.y));
	vec3 across = vec3(-wind.y, 0.0, wind.x);
	float wave = sin(t * 7.0 - TIME * 6.0) * 0.16 * t + sin(t * 13.0 - TIME * 9.0) * 0.05 * t;
	vec3 anchor = VERTEX;
	VERTEX = anchor + along * t * cloth_length + across * wave;
	NORMAL = normalize(across + vec3(wind.x, 0.0, wind.y) * cos(t * 7.0 - TIME * 6.0) * 0.6);
}
void fragment() {
	float n = texture(noise_tex, UV * vec2(0.5, 0.25)).r;
	ALBEDO = base * (0.7 + 0.5 * n);
	ROUGHNESS = 0.95;
	BACKLIGHT = base * 0.5;
}
