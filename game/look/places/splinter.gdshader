// A small splinter of a meteor, near enough to hold: dark glass, light far inside, bright along its edges. COLOR.r = height along it.
shader_type spatial;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	// flat faces: the light inside shows deeper in some than in others
	vec3 flat_normal = normalize(cross(dFdx(at), dFdy(at)));
	float facet = fract(sin(dot(floor(flat_normal * 7.0), vec3(12.9, 78.2, 37.7))) * 43758.5);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float along = sin(COLOR.r * 3.1416);
	ALBEDO = mix(vec3(0.030, 0.018, 0.075), vec3(0.10, 0.065, 0.22), facet);
	ROUGHNESS = 0.3;
	METALLIC = 0.1;
	SPECULAR = 0.35;
	float inside = smoothstep(0.1, 0.9, along) * (0.18 + 0.38 * facet);
	// a thread of light runs up the middle and shows brightest where the crystal is thickest
	float core = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(0.35, 1.0, along);
	EMISSION = deep.rgb * (inside * 0.7 + rim * 0.5) + mana.rgb * (rim * rim * 0.7 + core * (0.25 + 0.55 * facet));
}
