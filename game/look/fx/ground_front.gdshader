// The foot of a pressure front: a low roll of the ground's own dust that runs out over whatever ground is there. Lit by the scene.
shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_front, specular_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "surface.gdshaderinc"
#include "matter_light.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 origin;             // on the ground, under where the front starts
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform float front = 0.5;       // metres the front has run
uniform float spread = 0.75;     // cosine at the edge of the fan
uniform float rise = 0.0;        // metres the ground climbs for each metre along, as far as run_up
uniform float run_up = 1.0;
uniform float seed = 0.0;
uniform float strength = 0.0;
uniform vec4 body_color : source_color;

void vertex() {
	vec2 way = normalize(direction.xz + vec2(0.00001, 0.0)) * front;
	matter_sky = matter_sky_at(origin + vec3(way.x, rise * min(front, run_up) + 0.4, way.y));
}

void fragment() {
	AO = sky_ambient(matter_sky);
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
	float low = 1.0 - smoothstep(0.25, 0.60, abs(p.y - rise * min(r, run_up)));
	// dust rolls over ground, it does not climb walls
	vec3 lie = cross(dFdx(at), dFdy(at));
	low *= smoothstep(0.40, 0.75, abs(lie.y) / max(length(lie), 1e-7));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	LIGHT_VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	ALBEDO = drained(body_color.rgb * (0.85 + 0.3 * fine), 0.0);
	ALPHA = clamp((roll * (0.45 + 0.8 * fine) + streaks) * fan * low * strength, 0.0, 0.85);
}
