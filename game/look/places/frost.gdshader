// White frost on the ground in an exact circle: needles that point to the middle, thin in places, and thin light in it that swells slowly.
// The mesh lies on the ground; it is drawn a little nearer to the viewer so that the two never fight. UV = metres from the middle.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
uniform float radius = 5.2;
uniform float glow = 1.0;
uniform float gain = 1.0;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at -= normalize(at) * min(0.10, length(at) * 0.02);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x) / TAU;
	float cloud = texture(noise_tex, UV * 0.11 + 0.3).r;
	float grain = texture(noise_tex, UV * 0.9).r;
	// needles: noise pulled out along the way to the middle; whole turns, so there is no seam
	float needles = texture(noise_tex, vec2(a * 9.0, r * 0.10 + 0.2)).r * 0.6 + texture(noise_tex, vec2(a * 23.0, r * 0.22 + 0.7)).r * 0.4;
	float inner = 1.0 - r / radius;
	float edge = smoothstep(radius, radius - 0.05, r);
	float rim = smoothstep(radius - 0.55, radius - 0.04, r);
	float cover = clamp(0.40 + 0.75 * (needles - 0.35) + 0.5 * (cloud - 0.4) + 0.35 * rim + 0.25 * inner, 0.0, 1.0);
	vec3 ice = mix(vec3(0.17, 0.215, 0.29), vec3(0.60, 0.68, 0.78), smoothstep(0.35, 1.0, needles * 0.85 + grain * 0.45));
	ALBEDO = ice;
	ROUGHNESS = mix(0.55, 0.28, smoothstep(0.45, 0.65, grain));
	SPECULAR = 0.6;
	// cracks of light between the needles, strongest by the shard
	float crack = 1.0 - smoothstep(0.0, 0.045, abs(texture(noise_tex, UV * 0.17 + 0.61).r - 0.5));
	EMISSION = mix(deep.rgb, mana.rgb, 0.6) * crack * pow(max(inner, 0.0), 1.4) * 0.9 * glow * gain;
	ALPHA = edge * mix(0.16, 0.94, smoothstep(0.20, 0.85, cover));
}
