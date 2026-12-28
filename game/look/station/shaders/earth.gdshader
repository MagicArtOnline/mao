shader_type spatial;
// The editable site: turf where the old surface still lies, and under it brown earth with a paler clay band, then stone.
// UV = (metres under the original ground, height inside the site in metres). UV2.x = how deep the point lies under the
// original surface (about metres, negative in put-back earth).
// COLOR = r turf that feet have not worn, g freshly cut, b loose fill, a openness (low in corners).
#include "surface.gdshaderinc"
#include "sky_lit.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float relief(vec3 p, vec3 n, float stone, float fresh) {
	// stone breaks into ledges, earth into clods; a fresh cut keeps the strokes of the tool
	float clods = tri_noise(p, n, 0.62);
	float ledges = texture(noise_tex, vec2((p.x + p.z) * 0.10, p.y * 0.55 + clods * 0.35)).r;
	float strokes = texture(noise_tex, vec2((p.x - p.z) * 0.9, p.y * 0.12)).r;
	return mix(clods * 0.62, clods * 0.45 + ledges * 0.6, stone) + strokes * 0.30 * fresh * (1.0 - stone);
}

void fragment() {
	vec3 n = normalize(wn);
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine_top = mix(0.5, texture(noise_tex, wp.xz * 0.47).r, 0.75);
	float side_big = tri_noise(wp, n, 0.055);
	float side_mid = tri_noise(wp, n, 0.19);
	float fine = tri_noise(wp, n, 0.75);
	// layers that swell and thin out instead of running level
	float depth = UV.x + (side_big - 0.5) * 1.5 + (side_mid - 0.5) * 0.45 + (fine - 0.5) * 0.12;
	float open = COLOR.a;
	float fill = smoothstep(0.2, 0.8, COLOR.b + (fine - 0.5) * 0.7);
	float fresh = smoothstep(0.1, 0.9, max(COLOR.g, COLOR.b) + (side_mid - 0.5) * 0.9);

	// earth: dark and rooty just under the turf, browner below, one paler clay band, pebbles in groups
	vec3 topsoil = lin(vec3(0.36, 0.305, 0.26));
	vec3 brown = mix(lin(vec3(0.455, 0.38, 0.315)), lin(vec3(0.55, 0.465, 0.38)), smoothstep(0.3, 0.7, side_mid));
	vec3 clay = lin(vec3(0.625, 0.54, 0.44));
	vec3 col = mix(topsoil, brown, smoothstep(0.10, 0.60, depth));
	col = mix(col, clay, 0.55 * smoothstep(0.34, 0.05, abs(depth - 1.0)) * smoothstep(0.40, 0.55, side_mid));
	float peb = smoothstep(0.60, 0.66, tri_noise(wp, n, 1.6)) * smoothstep(0.48, 0.60, side_mid);
	col = mix(col, lin(vec3(0.56, 0.54, 0.50)), peb * 0.65);
	// crumbs and root holes, so the cut holds up from close by
	col *= mix(0.90, 1.05, smoothstep(0.15, 0.85, 0.5 * tri_noise(wp, n, 2.6) + 0.5 * tri_noise(wp.zxy, n.zxy, 1.1)));

	// stone comes in through the earth in lumps, more of it the deeper the cut
	float deep = max(depth - 1.75, 0.85 - UV.y + (side_big - 0.5) * 1.1);
	float stone = smoothstep(-0.10, 0.16, deep + (fine - 0.5) * 0.35) * (1.0 - fill);
	float ledge = texture(noise_tex, vec2((wp.x + wp.z) * 0.10, wp.y * 0.55 + side_mid * 0.35)).r;
	vec3 rock = lin(vec3(0.56, 0.55, 0.53)) * (0.70 + 0.40 * ledge + 0.28 * (fine - 0.5));
	rock *= mix(0.74, 1.0, smoothstep(0.34, 0.46, ledge));
	col = mix(col, rock, stone);

	// loose fill: crumbly, even, a little paler than the cut it came from
	vec3 loose = mix(lin(vec3(0.40, 0.335, 0.27)), lin(vec3(0.50, 0.425, 0.34)), smoothstep(0.38, 0.62, fine));
	col = mix(col, loose, fill);
	// a fresh cut is darker and damper; an old face has dried
	col *= mix(1.06, 0.78, fresh * (1.0 - 0.5 * fill));

	// where feet go the turf is worn down to pale trodden earth, the same as on the land around
	float edge = (mid - 0.5) * 0.9 + (fine_top - 0.5) * 0.5;
	float level = smoothstep(0.62, 0.85, n.y);
	float lying = smoothstep(0.13, 0.06, abs(UV2.x) + (fine - 0.5) * 0.08);
	col = mix(col, soil_color(big, mid, fine_top), lying * level * (1.0 - fresh));
	// turf lies on the old surface and creeps down the banks, leaving bare scars where they are steepest
	float hold = smoothstep(-0.10, 0.10, n.y - 0.34 + (side_mid - 0.5) * 1.5 + (side_big - 0.5) * 1.5 + (1.0 - open) * 0.35);
	float worn = smoothstep(0.42, 0.58, 1.0 - COLOR.r + edge * 0.35);
	float turf = lying * hold * (1.0 - worn);
	col = mix(col, turf_color(big, mid, mix(fine, fine_top, level)) * mix(0.84, 1.0, smoothstep(0.1, 0.8, n.y)), turf);

	ALBEDO = col * mix(0.66, 1.0, open);
	float sky = sky_at(wp + n * 0.4);
	AO = open * sky_ambient(sky);
	ROUGHNESS = mix(0.95, 0.66, fresh * (1.0 - turf));
	SPECULAR = mix(0.2, 0.42, fresh);

	const float e = 0.04;
	float amp = (1.0 - smoothstep(10.0, 26.0, length(VERTEX))) * mix(1.25, 0.35, turf) * mix(1.0, 1.5, fill);
	float h = relief(wp, n, stone, fresh);
	vec3 g = vec3(relief(wp + vec3(e, 0, 0), n, stone, fresh), relief(wp + vec3(0, e, 0), n, stone, fresh), relief(wp + vec3(0, 0, e), n, stone, fresh)) - h;
	vec3 nn = normalize(n - (g - n * dot(g, n)) * 1.5 * amp);
	// blades catch the light like the meadow does, not like the bank under them
	nn = normalize(mix(nn, vec3(0.0, 1.0, 0.0), turf * 0.45));
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	lit_sky = sky;
	lit_specular = SPECULAR;
}
