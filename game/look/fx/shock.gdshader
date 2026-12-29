// A pressure front: part of a shell that races away along the push. It bends the picture behind it, most at its rim, and squeezes a
// little pale vapour out of the air. Compatibility has no bending, only the vapour.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap, shadows_disabled, fog_disabled;
#include "res://look/reading/dead.gdshaderinc"
#include "matter_light.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
#endif
uniform vec3 center;             // where the front is now
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform float radius = 0.3;      // of the shell's opening
uniform float depth = 0.35;      // how far its middle leads the rim, as a share of the radius
uniform float bend = 1.0;
uniform float vapour = 0.5;
uniform float seed = 0.0;
uniform float flow = 0.0;
uniform vec4 body_color : source_color;
varying vec3 normal_view;
varying float ring;              // 0 in the middle, 1 at the rim
varying float turn;

void vertex() {
	matter_sky = matter_sky_at(center);
	ring = UV.x;
	turn = UV.y;
	vec3 z = normalize(direction);
	vec3 x = normalize(cross(z, abs(z.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 y = cross(x, z);
	float a = turn * 6.2831853;
	vec3 spoke = x * cos(a) + y * sin(a);
	vec3 at = center + spoke * ring * radius + z * depth * radius * sqrt(max(1.0 - ring * ring, 0.0));
	normal_view = (VIEW_MATRIX * vec4(normalize(spoke * ring + z * depth * 1.6 * sqrt(max(1.0 - ring * ring, 0.0)) + z * 0.05), 0.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	AO = sky_ambient(matter_sky);
	float around = turn * 6.2831853;
	vec2 circle = vec2(cos(around), sin(around));
	float n = texture(noise_tex, circle * 0.13 * (0.4 + ring) + seed).r;
	float fine = texture(noise_tex, circle * 0.30 * (0.3 + ring) - flow * 0.12 - seed).r;
	float band = smoothstep(0.45, 0.86, ring + (n - 0.5) * 0.16) * (1.0 - smoothstep(0.90, 1.0, ring + (fine - 0.5) * 0.06));
	float veil = smoothstep(0.1, 0.8, ring) * (1.0 - smoothstep(0.85, 1.0, ring));
	float near = smoothstep(0.12, 0.5, -VERTEX.z);
	float mist = (band * (0.35 + 1.1 * n * fine * 2.0) + veil * 0.10) * vapour * near;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	mist = clamp(mist * 0.6, 0.0, 0.5);
#else
	mist = clamp(mist * 0.34, 0.0, 0.32); // here the bent view does most of the work
#endif
	// vapour is lit like any other matter; the bent picture behind it is already lit
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = drained(body_color.rgb, 0.0);
	ALPHA = mist;
#else
	float push = (band + veil * 0.35) * bend * near;
	vec2 off = normalize(normal_view.xy + vec2(0.0001)) * vec2(1.0, -1.0) * push * 0.045 / max(-VERTEX.z * 0.4, 0.7);
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 0.0).rgb;
	// the squeezed air also shades: a touch darker ahead of the rim, a touch lighter behind it
	behind *= 1.0 + (0.5 - smoothstep(0.80, 0.95, ring)) * 0.35 * push;
	float seen = max(smoothstep(0.0, 0.15, push), mist);
	float share = mist / max(seen, 0.001);
	ALBEDO = drained(body_color.rgb * share, 0.0);
	EMISSION = drained(behind * (1.0 - share), 0.0);
	ALPHA = seen;
#endif
}
