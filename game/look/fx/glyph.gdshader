// Flat marks: the caster's own trace layer (sensing bracket, waiting ring) and the patch where heat enters. One quad each.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;

const int SENSE = 0;
const int SENSE_UNKNOWN = 1;
const int WAIT = 2;
const int HEAT = 3;
uniform int mode = 0;
uniform vec3 center;
uniform vec3 face = vec3(0.0);   // surface normal to lie on; zero: turn to the camera
uniform float size = 0.3;        // half the quad's edge, metres
uniform float progress = 0.0;
uniform int notches = 0;
uniform int dots = 0;
uniform float seed = 0.0;
uniform float strength = 1.0;
uniform float gain = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 edge_color : source_color;
uniform vec4 core_color : source_color;
uniform vec4 rim_color : source_color;
varying vec2 p;

void vertex() {
	p = VERTEX.xy * 2.0;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - center);
	vec3 n = length(face) > 0.5 ? normalize(mix(face, to_eye, 0.25)) : to_eye;
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.001), n));
	vec3 y = cross(n, x);
	vec3 at = (VIEW_MATRIX * vec4(center + (x * p.x + y * p.y) * size, 1.0)).xyz;
	// a little nearer to the eye along its own ray: same place on screen, not buried in the surface
	VERTEX = at * (1.0 - 0.14 / max(length(at), 0.5));
}

// distance to an arc of radius r centred on angle 0 (pointing along +x), half opening h, as a line
float arc(vec2 q, float r, float h) {
	float a = atan(q.y, q.x);
	float over = max(abs(a) - h, 0.0);
	return over > 0.0 ? length(q - r * vec2(cos(h), sin(h) * sign(q.y))) : abs(length(q) - r);
}

float ink(float d, float half_line) {
	float px = max(fwidth(d), 0.001);
	return 1.0 - smoothstep(half_line - px * 0.5, half_line + px, d);
}

void fragment() {
	float shape = 0.0;
	float under = 0.0;
	vec3 color = body_color.rgb;
	if (mode == SENSE || mode == SENSE_UNKNOWN) {
		// two brackets that come together and, when something was read, meet
		float close = smoothstep(0.0, 1.0, progress);
		bool known = mode == SENSE;
		float r = known ? mix(0.88, 0.6, close) : mix(0.88, 0.7, sin(close * 3.14159));
		float h = known ? mix(0.7, 1.5, close) : 0.75;
		vec2 q = vec2(abs(p.x), p.y);
		if (!known) q -= vec2(0.1 * close, 0.0);
		float d = arc(q, r, h);
		if (!known) d = max(d, 0.09 - abs(fract(atan(q.y, q.x) * 2.4 + 0.5) - 0.5) * 0.42);
		shape = ink(d, 0.036);
		under = ink(d, 0.078);
	} else if (mode == WAIT) {
		float len = length(p);
		float turn = atan(p.x, p.y);                       // 0 at the top, clockwise
		float ring = abs(len - 0.5);
		shape = ink(ring, 0.014) * 0.55;
		under = ink(ring, 0.045);
		float step_n = 6.28318 / float(max(notches, 1));
		float near = (round(turn / step_n)) * step_n;
		vec2 dir = vec2(sin(near), cos(near));
		vec2 q = vec2(dot(p, vec2(dir.y, -dir.x)), dot(p, dir) - 0.5);
		float tick = max(abs(q.x) - 0.045, abs(q.y) - 0.13);
		if (notches > 0) { shape = max(shape, ink(tick, 0.012)); under = max(under, ink(tick, 0.055)); }
		float step_d = 0.3927;                             // sixteen places, the most repeats a wait can have
		float first = -float(dots - 1) * 0.5;
		float slot = clamp(round(turn / step_d - first), 0.0, float(max(dots - 1, 0))) + first;
		vec2 dot_at = 0.86 * vec2(sin(slot * step_d), cos(slot * step_d));
		float bead = length(p - dot_at);
		if (dots > 0) { shape = max(shape, ink(bead, 0.05)); under = max(under, ink(bead, 0.09)); color = mix(color, core_color.rgb, ink(bead, 0.05) * 0.75); }
	} else {
		// heat: a soft patch with a few broad lobes, hottest where it was touched
		float a = atan(p.y, p.x);
		float lobe = 0.72 + 0.13 * sin(a * 3.0 + seed * 19.0) + 0.09 * sin(a * 5.0 + seed * 31.0);
		float d = length(p) / (lobe * max(progress, 0.05));
		color = mix(core_color.rgb * gain, body_color.rgb * gain, smoothstep(0.08, 0.36, d));
		color = mix(color, edge_color.rgb, smoothstep(0.45, 0.95, d));
		ALBEDO = color;
		ALPHA = strength * (1.0 - smoothstep(0.3, 1.0, d)) * 0.92;
	}
	if (mode != HEAT) {
		ALBEDO = mix(rim_color.rgb, mix(color, core_color.rgb, 0.25), shape);
		ALPHA = max(shape, under * 0.6) * strength;
	}
}
