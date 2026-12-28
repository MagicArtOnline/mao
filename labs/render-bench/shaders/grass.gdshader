shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "wind.gdshaderinc"
// Blades are spines (UV.x = side -1..1, UV.y = height 0..1); width is added here.
// INSTANCE_CUSTOM: x dryness, y random, z blade width factor, w clump height in metres.
uniform sampler2D state_mask : repeat_disable, filter_linear;
uniform float mask_size = 64.0;
global uniform vec4 dig;
varying vec3 tint;
varying float up_blade;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec4 st = texture(state_mask, root.xz / mask_size + 0.5);
	float t = UV.y;
	float shrink = 1.0;
	if (dig.z > 0.0) shrink = step(dig.z * 1.02, length(root.xz - dig.xy));
	VERTEX = root + (VERTEX - root) * shrink;
	vec2 push = wind_push(root.xz, TIME, INSTANCE_CUSTOM.w) * t * t * shrink;
	VERTEX.xz += push;
	VERTEX.y -= length(push) * 0.35 * t;
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	float dist = length(to_cam);
	vec3 side_cam = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	vec3 side_own = normalize(vec3(NORMAL.z, 0.0, -NORMAL.x) + vec3(0.0001, 0.0, 0.0));
	if (dot(side_own, side_cam) < 0.0) side_own = -side_own;
	vec3 side = normalize(mix(side_own, side_cam, 0.55));
	float w = 0.0070 * INSTANCE_CUSTOM.z * (1.0 - t * t * 0.92) * (1.0 + dist * 0.045) * shrink;
	VERTEX += side * UV.x * w;
	vec3 face = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
	if (dot(face, to_cam) < 0.0) face = -face;
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + face * 0.38 + side * UV.x * 0.25);
	up_blade = t;
	float dry = INSTANCE_CUSTOM.x;
	float rnd = INSTANCE_CUSTOM.y;
	vec3 low = mix(lin(vec3(0.225, 0.265, 0.15)), lin(vec3(0.36, 0.30, 0.19)), dry);
	vec3 top = mix(lin(vec3(0.475, 0.525, 0.30)), lin(vec3(0.755, 0.645, 0.40)), dry);
	tint = mix(low, top, smoothstep(0.0, 0.85, t)) * (0.84 + 0.32 * rnd);
	float frost = smoothstep(0.35, 0.75, st.b);
	tint = mix(tint, lin(vec3(0.73, 0.79, 0.82)), frost * (0.10 + 0.72 * t * (0.6 + 0.4 * rnd)));
	tint *= mix(1.0, 0.70, st.r);
	tint = mix(tint, vec3(0.02), smoothstep(0.2, 0.5, st.g));
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.78;
	SPECULAR = 0.18;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, up_blade));
	BACKLIGHT = tint * 0.75 * up_blade;
	if (!FRONT_FACING) NORMAL = -NORMAL; // the engine flips back faces; undo it
}
