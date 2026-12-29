// Generated land. CUSTOM0 and CUSTOM1 hold the shares of the eight grounds of regions.gd; low, high and traits are their rows.
// Grass and earth come out exactly as turf_color and soil_color paint them, so the station's own ground runs on into this one.
#include "surface.gdshaderinc"
uniform vec3 low[8];
uniform vec3 high[8];
uniform vec3 traits[8]; // x how matt, y how much in ledges, z how strong the relief
#ifdef FADING
instance uniform float seen = 1.0;
#endif
varying vec3 wp;
varying vec3 wn;
varying vec4 share_a;
varying vec4 share_b;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	share_a = CUSTOM0;
	share_b = CUSTOM1;
}

float height_detail(vec3 p, vec3 n) {
	return tri_noise(p, n, 0.55) * 0.35 + tri_noise(p, n, 0.17) * 0.6;
}

void fragment() {
#ifdef FADING
	// interleaved gradient noise: an even dither at every share
	if (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= seen) discard;
#endif
	vec3 n = normalize(wn);
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine = mix(0.5, tri_noise(wp, n, 0.47), 0.75);
	float ledge = texture(noise_tex, vec2((wp.x + wp.z) * 0.003, wp.y * 0.10 + big * 0.10 + mid * 0.015)).r;
	float dry = smoothstep(0.36, 0.60, big * 0.65 + mid * 0.35);
	// where two grounds meet the coarse grain decides, not a blur
	vec3 col = vec3(0.0);
	vec3 trait = vec3(0.0);
	float all = 0.0;
	for (int i = 0; i < 8; i++) {
		float w = i < 4 ? share_a[i] : share_b[i - 4];
		if (w < 0.004) continue;
		w = max(w + (fract(float(i) * 0.37 + 0.2) < 0.5 ? 1.0 : -1.0) * (mid * 0.6 + fine * 0.4 - 0.5) * 0.9 * min(w, 1.0 - w) * 2.0, 0.001);
		w *= w;
		float ledges = traits[i].y;
		vec3 c = mix(lin(low[i]), lin(high[i]), mix(dry, smoothstep(0.30, 0.70, ledge), ledges)) * (0.86 + 0.28 * fine);
		c *= mix(1.0, mix(0.80, 1.05, smoothstep(0.36, 0.52, ledge)), ledges);
		col += c * w;
		trait += traits[i] * w;
		all += w;
	}
	trait /= max(all, 0.0001);
	ALBEDO = col / max(all, 0.0001);
	ROUGHNESS = trait.x;
	SPECULAR = mix(0.55, 0.22, smoothstep(0.3, 0.9, trait.x));

	float amp = (1.0 - smoothstep(18.0, 40.0, length(VERTEX))) * trait.z;
	vec3 bent = n;
	if (amp > 0.0) {
		const float e = 0.05;
		float h = height_detail(wp, n);
		vec3 g = vec3(height_detail(wp + vec3(e, 0.0, 0.0), n), height_detail(wp + vec3(0.0, e, 0.0), n), height_detail(wp + vec3(0.0, 0.0, e), n)) - h;
		bent = normalize(n - (g - n * dot(g, n)) * 2.6 * amp);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
