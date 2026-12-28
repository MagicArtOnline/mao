shader_type particles;
// A made-up "measured spell": three braided streams climbing out of the cracked rock.
uniform float height = 5.2;
uniform float radius = 1.9;
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void start() {
	float id = float(INDEX);
	CUSTOM.x = h1(id + 1.0);
	CUSTOM.y = h1(id + 7.7);
	CUSTOM.z = floor(mod(id, 3.0));
	CUSTOM.w = h1(id + 3.1);
	TRANSFORM = EMISSION_TRANSFORM;
}
void process() {
	float t = fract(CUSTOM.x + TIME * (0.07 + 0.03 * CUSTOM.y));
	float stream = CUSTOM.z;
	float a = t * 9.0 + stream * 2.0944 + TIME * 0.5;
	float r = radius * (0.25 + 0.95 * sin(t * 3.1416)) + (CUSTOM.y - 0.5) * 0.35;
	vec3 p = vec3(cos(a) * r, t * height, sin(a) * r);
	p += vec3(h1(CUSTOM.w) - 0.5, h1(CUSTOM.w + 0.2) - 0.5, h1(CUSTOM.w + 0.4) - 0.5) * 0.28;
	float s = (0.35 + 0.9 * CUSTOM.w * CUSTOM.w) * smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.75, t);
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3].xyz = (EMISSION_TRANSFORM * vec4(p, 1.0)).xyz;
	TRANSFORM[0].xyz *= s;
	TRANSFORM[1].xyz *= s;
	TRANSFORM[2].xyz *= s;
	vec3 c = stream < 0.5 ? vec3(0.10, 0.70, 1.0) : (stream < 1.5 ? vec3(0.42, 0.10, 1.0) : vec3(1.0, 0.20, 0.015));
	COLOR = vec4(c, 1.0);
}
