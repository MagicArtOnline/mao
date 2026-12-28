// One strand of mana: a thin tapering ribbon along a curve, always turned to the camera. The strip covers only the part of the
// path between tail and head, so its points go where they are seen. Light core, coloured body, dark rim, a little coloured air.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;

uniform vec3 p0;
uniform vec3 p1;
uniform vec3 p2;
uniform vec3 p3;
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float width = 0.013;
uniform float min_pixels = 2.0;
uniform float seed = 0.0;
uniform float curl = 0.03;       // metres of slow sideways wander
uniform float droop = 0.0;       // metres the far end has fallen
uniform float fray = 0.0;        // the tip splits into loose ends
uniform float gaps = 0.0;        // the strand is broken into short pieces: it never became whole
uniform float blunt = 0.0;       // the tip is cut flat instead of pointed
uniform float turned = 0.0;      // how far the body has become the second colour, from the head back
uniform float strength = 1.0;    // overall opacity
uniform float softness = 0.0;    // 1: a plume of warm air rather than a line
uniform float halo = 0.2;
uniform float gain = 1.0;
uniform vec4 body_color : source_color;
uniform vec4 turn_color : source_color;
uniform vec4 core_color : source_color;
uniform vec4 rim_color : source_color;
varying float along;
varying float path;
varying float near_fade;
varying flat float reach;

const float SPREAD = 4.0;        // the strip is this many times wider than the coloured body

vec3 curve(float t) {
	float r = 1.0 - t;
	vec3 at = r * r * r * p0 + 3.0 * r * r * t * p1 + 3.0 * r * t * t * p2 + t * t * t * p3;
	float loose = sin(3.14159 * clamp(t, 0.0, 1.0));
	vec3 wander = vec3(sin(t * 7.0 + seed * 11.0), cos(t * 6.0 + seed * 17.0), sin(t * 5.0 + seed * 23.0));
	return at + wander * curl * loose - vec3(0.0, droop * t * t, 0.0);
}

void vertex() {
	along = VERTEX.x;
	path = mix(tail, head, along);
	vec3 at = curve(path);
	vec3 tangent = normalize(curve(path + 0.01) - curve(path - 0.01) + vec3(0.0, 0.00001, 0.0));
	vec3 eye = CAMERA_POSITION_WORLD - at;
	float dist = length(eye);
	vec3 across = normalize(cross(tangent, eye) + vec3(0.0, 0.00001, 0.0));
	float pixel = dist * 2.0 / (PROJECTION_MATRIX[1][1] * 720.0);
	// The strip keeps one width along its length and the outline is cut in the fragment stage: a strip that narrows would shear
	// its texture between the two triangles of each step.
	reach = SPREAD * (1.0 + 0.8 * step(0.001, max(fray, blunt)));
	float half_width = max(width, min_pixels * pixel) * 0.5 * reach;
	half_width *= mix(1.0, 0.35 + 1.8 * along, softness);
	near_fade = smoothstep(0.18, 0.5, dist);
	VERTEX = (VIEW_MATRIX * vec4(at + across * VERTEX.y * half_width, 1.0)).xyz;
}

void fragment() {
	float side = UV.y * 2.0 - 1.0;
	float across = abs(side) * reach;
	// tail thin, a slight swell behind the head, then a point (or a cut end with a small bar when it was simply stopped)
	float shape = pow(along, 0.7) * (1.0 + 0.8 * smoothstep(0.1, 0.5, head - tail) * exp(-pow((along - 0.88) / 0.07, 2.0)));
	shape *= mix(smoothstep(0.0, 1.0, (1.0 - along) / 0.14), 1.0, max(blunt, fray));
	shape += 2.6 * blunt * smoothstep(0.965, 0.975, along);
	// three loose ends that part towards the tip, each thinning to nothing
	float open = fray * smoothstep(0.6, 1.0, along);
	across = min(across, abs(across - 4.6 * open));
	shape *= 1.0 - 0.75 * open;
	float d = across / max(shape, 0.02);
	float px = max(fwidth(d), 0.001);
	float core = 1.0 - smoothstep(0.34 - px, 0.34 + px, d);
	float body = 1.0 - smoothstep(0.86 - px, 0.86 + px, d);
	float rim = 1.0 - smoothstep(1.32 - px, 1.32 + px, d);
	vec3 tint = mix(body_color.rgb, turn_color.rgb, smoothstep(1.0 - turned, 1.2 - turned, along + 0.2 * turned));
	vec3 lit = mix(tint, core_color.rgb, core * smoothstep(0.1, 0.8, along)) * mix(1.0, gain, body);
	vec3 color = mix(mix(tint, rim_color.rgb, rim), lit, body);
	float air = halo * pow(max(0.0, 1.0 - abs(side)), 2.0);
	float a = max(max(body, rim * 0.62), air * smoothstep(0.0, 0.3, shape));
	// a plume is all soft body: no core, no rim
	float puff = pow(max(0.0, 1.0 - abs(side)), 1.5) * (1.0 - smoothstep(0.35, 1.0, along)) * 0.5;
	color = mix(color, tint, softness);
	a = mix(a, puff, softness);
	if (gaps > 0.0) a *= smoothstep(0.38, 0.5, abs(fract(path * 13.0 + seed) - 0.5) + 0.5 - gaps * 0.35);
	ALBEDO = color;
	ALPHA = a * strength * near_fade * smoothstep(0.0, 0.3, along);
}
