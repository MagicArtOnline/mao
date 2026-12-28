shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
// Hair. COLOR = chance per lock, kind, how far out or along (0 root, 1 tip). Layers: UV.x = metres inside the hairline.
// Locks and cords: UV = across and along, UV2.x = metres from the root. CUSTOM0 = place on the average head.
uniform bool first_person = false;
uniform vec3 colour : source_color = vec3(0.2, 0.14, 0.1);
uniform vec3 roots : source_color = vec3(0.2, 0.14, 0.1);
uniform float root_length = 0.0;
uniform float grey = 0.0;
varying vec3 home;
varying float depth;

void vertex() {
	home = CUSTOM0.xyz;
	depth = CUSTOM0.w;
}

float coils(vec3 p, out float ridge) {
	// small rings: the distance to a circle in each cell
	vec3 q = p + 0.35 * vec3(noise3(p * 1.7), noise3(p * 1.7 + 9.0), noise3(p * 1.7 + 17.0));
	float a = noise3(q), b = noise3(q * 2.1 + 5.0);
	ridge = 1.0 - abs(a - 0.5) * 2.0;
	return a * 0.6 + b * 0.4;
}

void fragment() {
	if (first_person) discard;
	float kind = COLOR.g, tip = COLOR.b, chance = COLOR.r;
	float px = max(length(dFdx(home)), length(dFdy(home)));
	float shade = 1.0, height = 0.0, from_root = UV2.x;
	vec3 c = colour;
	float strand = 0.5;
	if (kind < 0.2) {
		// short straight hair: every layer keeps fewer points
		float a = noise3(home * 1250.0), b = noise3(home * 420.0);
		float keep = a * 0.62 + b * 0.38;
		float cut = mix(0.16, 0.66, tip) + 0.25 * (1.0 - smoothstep(0.0, 0.010, UV.x));
		if (keep < cut * (1.0 - smoothstep(0.002, 0.006, px) * 0.5)) discard;
		shade = mix(0.42, 1.12, tip) * (0.85 + 0.3 * b);
		strand = a;
	} else if (kind < 0.45) {
		float size = depth > 0.028 ? 150.0 : 230.0, ridge;
		float n = coils(home * size, ridge);
		float fine = noise3(home * size * 5.0);
		float keep = n * 0.7 + fine * 0.3;
		float cut = depth > 0.028 ? mix(-0.2, 0.64, smoothstep(0.35, 1.0, tip)) : mix(0.1, 0.60, tip);
		cut += 0.22 * (1.0 - smoothstep(0.0, 0.012, UV.x));
		if (keep < cut) discard;
		shade = mix(0.40, 1.15, smoothstep(0.35, 0.68, keep)) * mix(0.55, 1.05, tip);
		height = (n * 0.8 + fine * 0.2) * 0.0035;
		strand = fine;
	} else {
		bool cord = kind > 0.7;
		if (cord) {
			float twist = sin(UV2.x * 520.0 + UV.x * 6.2831 + chance * 6.0) * 0.5 + 0.5;
			float fuzz = noise3(vec3(UV.x * 14.0, UV2.x * 900.0, chance * 50.0));
			shade = 0.72 + 0.28 * twist * (0.6 + 0.8 * fuzz);
			height = twist * 0.0007 + fuzz * 0.0006;
			strand = fuzz;
			shade *= mix(0.55, 1.0, smoothstep(0.0, 0.02, from_root));
		} else {
			float x = UV.x + 0.04 * sin(UV2.x * 60.0 + chance * 20.0);
			float coarse = noise3(vec3(x * 7.0, UV2.x * 7.0, chance * 60.0)), fine = noise3(vec3(x * 34.0, UV2.x * 12.0, chance * 90.0));
			strand = coarse * 0.5 + fine * 0.5;
			// the lock thins out into strands at its sides and its tip
			float side = abs(UV.x - 0.5) * 2.0;
			float open = max(smoothstep(0.74, 1.05, side), smoothstep(0.80, 1.04, UV.y + side * 0.10));
			if (strand < open * 0.75) discard;
			shade = (0.80 + 0.36 * strand) * (0.88 + 0.24 * chance) * mix(0.62, 1.0, smoothstep(0.0, 0.03, from_root)) * mix(1.0, 0.72, side * side);
			height = strand * 0.0007;
		}
	}
	c = mix(roots, c, smoothstep(root_length * 0.7, root_length * 1.2 + 0.0005, from_root + (strand - 0.5) * 0.012));
	c = mix(c, c * 1.18, 0.6 * smoothstep(0.3, 1.0, tip) * (1.0 - step(kind, 0.45)));
	// grey comes as single strands
	float white = step(1.0 - grey, hash13(vec3(floor(UV.x * 26.0), chance * 517.0, kind)) * step(0.45, kind));
	white = mix(white, grey, smoothstep(0.0004, 0.0016, px * (kind > 0.45 ? 1.0 : 0.0)));
	c = mix(c, lin(vec3(0.72, 0.71, 0.69)), white * 0.7);
	ALBEDO = c * shade;
	ROUGHNESS = kind < 0.45 ? 0.75 : 0.5;
	SPECULAR = 0.3;
	vec3 n = NORMAL;
	NORMAL = bump(n, VERTEX, height * (1.0 - smoothstep(0.001, 0.004, px)));
	RIM = kind < 0.45 ? 0.25 : 0.12;
	RIM_TINT = 0.9;
}
