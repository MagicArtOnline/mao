// The thing that is read, laid over the grey world by its own mesh and the depth test: exactly its shape, also behind grass. It shows the
// picture as it was before the grey, a little crisper, with the fine relief of its material, and rings around the place that was touched.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float undo = 1.0;         // grey_world.gd: _undo()
uniform float relief = 1.0;
uniform float grain = 0.008;     // metres
uniform vec3 lamp;               // where the reading light stands, in the world
uniform vec3 touch;              // the touched place, in the world
uniform int rings = 1;
uniform bool broken = false;     // nothing was felt
uniform float ring_size = 0.03;  // metres
uniform vec3 ring_color : source_color = vec3(1.0);
// the reading light comes on top of the sun: above this the surface keeps its colour instead of going white
const float KNEE = 0.40;
const float HOLD = 1.1;
varying vec3 op;
varying vec3 on;
varying vec3 to_lamp;

void vertex() {
	op = VERTEX;
	on = NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	to_lamp = normalize(inverse(mat3(MODEL_MATRIX)) * (lamp - wp));
	// a hair nearer along the line of sight: the same place on the screen, safely in front of the surface it repeats
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9985, 1.0);
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float bumps(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// How much brighter a bump is on the side of the light; gone where a grain is smaller than a pixel.
float lit_grain(vec3 p, vec3 along, float size) {
	float seen = 1.0 - smoothstep(0.25, 0.7, length(fwidth(p)) / size);
	return seen <= 0.0 ? 0.0 : (bumps(p / size) - bumps((p + along * size * 0.45) / size)) * seen;
}

void fragment() {
	vec3 picture = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 around = (textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), 0.0).rgb + textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), 0.0).rgb
		+ textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), 0.0).rgb + textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), 0.0).rgb) * 0.25;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// not at the very edge, where the neighbours belong to something else
	float inner = smoothstep(0.12, 0.45, facing) * amount;
	vec3 w = vec3(0.2126, 0.7152, 0.0722);
	float light = max(dot(picture, w), 0.0001);
	float crisp = clamp((light - dot(around, w)) / light, -0.3, 0.3) * 0.7;
	vec3 along = normalize(to_lamp - normalize(on) * dot(to_lamp, normalize(on)) + vec3(0.0001));
	float raised = (lit_grain(op, along, grain) + lit_grain(op, along, grain * 2.7)) * 0.42 * relief;
	float over = max(light - KNEE, 0.0);
	float held = mix(1.0, (light - over + over / (1.0 + over * HOLD)) / light, amount);
	vec3 c = picture * held * (1.0 + (crisp + clamp(raised, -0.3, 0.3)) * inner);

	// rings on the surface: their number and colour are the warmth that was felt
	// flat to the eye around the touched place, because the drawn surface may lie a little off the one that was touched
	vec3 at = (VIEW_MATRIX * vec4(touch, 1.0)).xyz;
	vec2 from = VERTEX.xy * (at.z / VERTEX.z) - at.xy;
	float d = length(from);
	float line = max(fwidth(d) * 0.9, ring_size * 0.045);
	float mark = 0.0;
	float shade = 0.0;
	for (int i = 0; i < rings; i++) {
		float r = ring_size * (1.0 + 0.55 * float(i)) * mix(0.4, 1.0, amount);
		float off = abs(d - r);
		mark = max(mark, 1.0 - smoothstep(line * 0.5, line * 1.6, off));
		shade = max(shade, 1.0 - smoothstep(line, line * 4.0, off));
	}
	if (broken) {
		float dash = smoothstep(0.35, 0.5, abs(fract(atan(from.y, from.x) * 1.2732395) - 0.5) * 2.0);
		mark *= dash;
		shade *= dash;
	}
	c *= 1.0 - 0.62 * shade * amount;
	ALBEDO = mix(c * undo, ring_color, mark * amount * 0.92);
}
