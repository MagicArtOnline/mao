// A small star of light that shows now and then on what can be taken, so that it is found in the grass. Always about as large on the
// screen; gone far away and quite near. Each thing has its own moment.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.78);
uniform float calm = 0.0;
const float EVERY = 2.1;
varying float strength;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	float far = distance(middle, CAMERA_POSITION_WORLD);
	float own = fract(sin(dot(floor(middle.xz * 4.0), vec2(12.9898, 78.233))) * 43758.5453);
	float moment = fract(TIME / EVERY + own) * EVERY;
	float flare = smoothstep(0.0, 0.22, moment) * smoothstep(0.75, 0.25, moment);
	strength = mix(flare, 0.35, calm) * smoothstep(22.0, 14.0, far) * smoothstep(1.2, 2.2, far);
	float turn = mix(moment * 0.8, 0.0, calm);
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	float reach = far * 0.036 * (0.6 + 0.4 * flare);
	vec3 toward = normalize(CAMERA_POSITION_WORLD - middle);
	vec3 at = middle + toward * 0.16 + (INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y) * reach;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float star = exp(-14.0 * p.x) * exp(-2.6 * p.y * p.y * 6.0) + exp(-14.0 * p.y) * exp(-2.6 * p.x * p.x * 6.0);
	float heart = exp(-26.0 * dot(p, p));
	ALBEDO = tint * (star * 0.55 + heart) * (1.0 - smoothstep(0.8, 1.0, max(p.x, p.y)));
	ALPHA = clamp(strength, 0.0, 1.0);
}
