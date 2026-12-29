shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "wind.gdshaderinc"
#include "surface.gdshaderinc"
#include "sky_lit.gdshaderinc"
// Blades are spines (UV.x = side -1..1, UV.y = height 0..1); width is added here so far blades do not flicker away.
// INSTANCE_CUSTOM: x dryness, y random, z blade width factor, w clump height in metres.
// Each clump shrinks into the ground somewhere between fade.x and fade.y metres from the viewer, so a layer thins out softly.
uniform vec2 fade = vec2(16.0, 38.0);
// The frozen stain by the shard: middle (x, z) and radius. The blades in it are white with frost.
uniform vec3 frost = vec3(1.0e7, 1.0e7, 0.0);
varying vec3 tint;
varying float up_blade;
varying float sky;
void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = UV.y;
	float gone = mix(fade.x, fade.y - 3.0, fract(INSTANCE_CUSTOM.y * 7.31));
	VERTEX = mix(root, VERTEX, smoothstep(gone + 3.0, gone, distance(CAMERA_POSITION_WORLD, root)));
	vec2 push = wind_push(root.xz, TIME, INSTANCE_CUSTOM.w) * t * t;
	VERTEX.xz += push;
	VERTEX.y -= length(push) * 0.35 * t;
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	vec3 side_cam = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	vec3 side_own = normalize(vec3(NORMAL.z, 0.0, -NORMAL.x) + vec3(0.0001, 0.0, 0.0));
	if (dot(side_own, side_cam) < 0.0) side_own = -side_own;
	vec3 side = normalize(mix(side_own, side_cam, 0.55));
	float w = 0.0085 * INSTANCE_CUSTOM.z * (1.0 - t * t * 0.92) * (1.0 + length(to_cam) * 0.045);
	VERTEX += side * UV.x * w;
	vec3 face = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
	if (dot(face, to_cam) < 0.0) face = -face;
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + face * 0.38 + side * UV.x * 0.25);
	up_blade = t;
	sky = sky_at(root + vec3(0.0, 0.4, 0.0));
	// the colour of the ground under it, darker at the root and drier at the tip, so a meadow is one calm surface
	vec3 ground = turf_color(textureLod(noise_tex, root.xz * 0.021, 0.0).r, textureLod(noise_tex, root.xz * 0.11 + 0.37, 0.0).r, 0.5);
	vec3 straw = mix(lin(vec3(0.50, 0.52, 0.34)), lin(vec3(0.69, 0.615, 0.43)), INSTANCE_CUSTOM.x);
	tint = mix(ground * 0.72, mix(ground * 1.12, straw, 0.45), smoothstep(0.0, 0.9, t)) * (0.88 + 0.24 * INSTANCE_CUSTOM.y);
	tint = mix(tint, vec3(0.42, 0.49, 0.57), step(distance(root.xz, frost.xy), frost.z) * mix(0.45, 0.9, t));
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.78;
	SPECULAR = 0.18;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, up_blade)) * sky_ambient(sky);
	BACKLIGHT = tint * 0.75 * up_blade;
	if (!FRONT_FACING) NORMAL = -NORMAL; // the engine flips back faces; undo it
	lit_sky = sky;
	lit_specular = SPECULAR;
}
