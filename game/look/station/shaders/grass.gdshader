shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "wind.gdshaderinc"
#include "color.gdshaderinc"
#include "sky_light.gdshaderinc"
// Blades are spines (UV.x = side -1..1, UV.y = height 0..1); width is added here so far blades do not flicker away.
// INSTANCE_CUSTOM: x dryness, y random, z blade width factor, w clump height in metres.
varying vec3 tint;
varying float up_blade;
varying float sky;
void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = UV.y;
	vec2 push = wind_push(root.xz, TIME, INSTANCE_CUSTOM.w) * t * t;
	VERTEX.xz += push;
	VERTEX.y -= length(push) * 0.35 * t;
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	vec3 side_cam = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	vec3 side_own = normalize(vec3(NORMAL.z, 0.0, -NORMAL.x) + vec3(0.0001, 0.0, 0.0));
	if (dot(side_own, side_cam) < 0.0) side_own = -side_own;
	vec3 side = normalize(mix(side_own, side_cam, 0.55));
	float w = 0.0070 * INSTANCE_CUSTOM.z * (1.0 - t * t * 0.92) * (1.0 + length(to_cam) * 0.045);
	VERTEX += side * UV.x * w;
	vec3 face = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
	if (dot(face, to_cam) < 0.0) face = -face;
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + face * 0.38 + side * UV.x * 0.25);
	up_blade = t;
	sky = sky_at(root + vec3(0.0, 0.25, 0.0));
	float dry = INSTANCE_CUSTOM.x;
	vec3 low = mix(lin(vec3(0.26, 0.29, 0.19)), lin(vec3(0.38, 0.33, 0.235)), dry);
	vec3 top = mix(lin(vec3(0.46, 0.50, 0.32)), lin(vec3(0.69, 0.615, 0.43)), dry);
	tint = mix(low, top, smoothstep(0.0, 0.85, t)) * (0.84 + 0.32 * INSTANCE_CUSTOM.y);
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.78;
	SPECULAR = 0.18;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, up_blade)) * sky_ambient(sky);
	BACKLIGHT = tint * 0.75 * up_blade;
	if (!FRONT_FACING) NORMAL = -NORMAL; // the engine flips back faces; undo it
	EMISSION = sky_less_fill(sky, ALBEDO, NORMAL, VIEW, ROUGHNESS, BACKLIGHT, VIEW_MATRIX);
}
