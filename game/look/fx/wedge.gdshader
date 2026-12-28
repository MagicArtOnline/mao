// Force: a flattened wedge that shoots out along the push and thins away. It is only lifted matter, so it takes the ground's
// colour and the scene's light; nothing here shines.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap, shadows_disabled;

uniform vec3 origin;
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform vec3 across = vec3(1.0, 0.0, 0.0);
uniform float reach = 1.0;
uniform float progress = 0.0;
uniform float seed = 0.0;
uniform float strength = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 rim_color : source_color;
varying vec2 q;

void vertex() {
	q = vec2(VERTEX.x, VERTEX.y);
	float open = mix(0.1, 0.42, q.x);
	vec3 lift = cross(across, direction) * (1.0 - q.y * q.y) * 0.12 * q.x;
	// swept back like a bow wave, so that it points where it goes even in a still
	vec3 at = origin + (direction * (q.x - 0.42 * abs(q.y) * q.x) + across * q.y * open + lift) * reach;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	float front = 1.05 * (1.0 - pow(1.0 - progress, 3.0));
	float behind = front - q.x;
	// long soft streaks along the force
	float streak = 0.55 + 0.25 * sin(q.y * 17.0 + seed * 9.0) + 0.2 * sin(q.y * 41.0 + seed * 23.0);
	float body = smoothstep(0.0, 0.05, behind) * (1.0 - smoothstep(0.05, 0.3 + 0.5 * streak, behind));
	float edge = 1.0 - smoothstep(0.03, 0.09, abs(behind - 0.04));
	body *= smoothstep(0.0, 0.25, q.x) * (1.0 - smoothstep(0.55, 1.0, abs(q.y))) * mix(streak, 1.0, edge);
	// both faces take the light of the open sky
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(body_color.rgb, rim_color.rgb, edge * 0.45);
	ALPHA = clamp(body * 0.7 + edge * 0.3 * body, 0.0, 1.0) * strength * (1.0 - smoothstep(0.45, 1.0, progress));
}
