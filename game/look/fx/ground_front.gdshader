// The foot of a pressure front: a low roll of the ground's own dust that runs out over whatever ground is there. Lit by the scene.
shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_front, specular_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "surface.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 origin;             // on the ground, under where the front starts
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform float front = 0.5;       // metres the front has run
uniform float spread = 0.75;     // cosine at the edge of the fan
uniform float seed = 0.0;
uniform float strength = 0.0;
uniform vec4 body_color : source_color;

void fragment() {
	vec3 at = surface_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	vec3 p = at - origin;
	float r = length(p.xz);
	vec2 way = p.xz / max(r, 0.001);
	float facing = dot(way, normalize(direction.xz + vec2(0.00001, 0.0)));
	float n = texture(noise_tex, way * 0.28 + vec2(seed, r * 0.10 - front * 0.12) + at.xz * 0.05).r;
	float fine = texture(noise_tex, at.xz * 0.35 + seed).r;
	float behind = front - r + (n - 0.5) * 0.30;
	float roll = smoothstep(-0.03, 0.05, behind) * exp(-max(behind, 0.0) * 5.5);
	float streaks = smoothstep(-0.02, 0.1, behind) * exp(-max(behind, 0.0) * 1.7) * smoothstep(0.48, 0.72, n) * 0.55;
	float fan = smoothstep(spread - 0.28, spread + 0.10, facing + (n - 0.5) * 0.2);
	float low = 1.0 - smoothstep(0.10, 0.35, abs(p.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	LIGHT_VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	ALBEDO = body_color.rgb * (0.85 + 0.3 * fine);
	ALPHA = clamp((roll * (0.45 + 0.8 * fine) + streaks) * fan * low * strength, 0.0, 0.85);
}
