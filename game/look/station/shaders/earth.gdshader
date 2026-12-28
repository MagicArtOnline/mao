shader_type spatial;
// The editable site as a cut through the ground: turf, brown earth with one paler clay band, then stone.
// UV = (metres under the original surface, height inside the site in metres).
// COLOR = r turf still there, g freshly cut, b loose fill, a openness (low in corners).
#include "surface.gdshaderinc"
#include "sky_light.gdshaderinc"
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float relief(vec3 p, vec3 n, float stone, float fresh) {
	// stone breaks into long flat ledges, earth into clods; a fresh cut keeps the strokes of the tool
	float clods = tri_noise(p, n, 0.62);
	float ledges = texture(noise_tex, vec2((p.x + p.z) * 0.10, p.y * 0.85)).r;
	float strokes = texture(noise_tex, vec2((p.x - p.z) * 0.9, p.y * 0.12)).r;
	return mix(clods * 0.62, clods * 0.3 + ledges * 0.8, stone) + strokes * 0.35 * fresh * (1.0 - stone);
}

void fragment() {
	vec3 n = normalize(wn);
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine_top = mix(0.5, texture(noise_tex, wp.xz * 0.47).r, 0.75);
	float side_mid = tri_noise(wp, n, 0.19);
	float fine = tri_noise(wp, n, 0.75);
	float depth = UV.x + (side_mid - 0.5) * 0.34 + (fine - 0.5) * 0.10;
	float fresh = COLOR.g;
	float fill = COLOR.b;
	float open = COLOR.a;

	// earth: dark and rooty just under the turf, browner below, one paler clay band, pebbles in groups
	vec3 topsoil = lin(vec3(0.33, 0.28, 0.24));
	vec3 brown = mix(lin(vec3(0.455, 0.38, 0.315)), lin(vec3(0.55, 0.465, 0.38)), smoothstep(0.3, 0.7, side_mid));
	vec3 clay = lin(vec3(0.665, 0.58, 0.47));
	vec3 col = mix(topsoil, brown, smoothstep(0.18, 0.52, depth));
	col = mix(col, clay, 0.75 * smoothstep(0.17, 0.06, abs(depth - 0.98)));
	float peb = smoothstep(0.60, 0.66, tri_noise(wp, n, 1.6)) * smoothstep(0.48, 0.60, side_mid);
	col = mix(col, lin(vec3(0.56, 0.54, 0.50)), peb * 0.65);

	// crumbs and root holes, so the cut holds up from close by
	float crumb = tri_noise(wp, n, 2.6);
	col *= mix(0.86, 1.06, smoothstep(0.36, 0.60, crumb));

	// stone: under about a metre and a half, and always in the lowest layer
	float deep = max(depth - 1.55, 1.02 - UV.y + (side_mid - 0.5) * 0.34);
	float stone = smoothstep(-0.05, 0.07, deep) * (1.0 - fill);
	float ledge = texture(noise_tex, vec2((wp.x + wp.z) * 0.10, wp.y * 0.85)).r;
	vec3 rock = lin(vec3(0.58, 0.58, 0.57)) * (0.62 + 0.5 * ledge + 0.28 * (fine - 0.5));
	rock *= mix(0.62, 1.0, smoothstep(0.36, 0.44, ledge));
	col = mix(col, rock, stone);

	// loose fill: crumbly, even, a little paler than the cut it came from
	vec3 loose = mix(lin(vec3(0.425, 0.35, 0.29)), lin(vec3(0.565, 0.475, 0.39)), smoothstep(0.38, 0.62, fine));
	col = mix(col, loose, fill);

	// a fresh cut is darker and damper; an old face has dried and gathered dust and moss
	col *= mix(1.06, 0.76, fresh * (1.0 - 0.5 * fill));
	float moss = smoothstep(0.52, 0.66, side_mid + n.y * 0.30 - 0.10 * smoothstep(0.3, 0.9, UV.x)) * (1.0 - fresh) * (1.0 - fill);
	col = mix(col, lin(vec3(0.36, 0.375, 0.24)), moss * 0.55);

	// turf: the whole top while it is there, and a ragged lip over the edge
	float lip = 0.13 + (fine - 0.5) * 0.26 + (side_mid - 0.5) * 0.22;
	float turf = COLOR.r * smoothstep(0.03, -0.03, UV.x - lip);
	col = mix(col, turf_color(big, mid, fine_top) * mix(0.72, 1.0, smoothstep(0.2, 0.8, n.y)), turf);

	ALBEDO = col * mix(0.50, 1.0, open);
	float sky = sky_at(wp + n * 0.4);
	AO = open * sky_ambient(sky);
	ROUGHNESS = mix(0.95, 0.66, fresh * (1.0 - turf));
	SPECULAR = mix(0.2, 0.42, fresh);

	const float e = 0.04;
	float amp = (1.0 - smoothstep(10.0, 26.0, length(VERTEX))) * mix(1.25, 0.35, turf) * mix(1.0, 1.5, fill);
	float h = relief(wp, n, stone, fresh);
	vec3 g = vec3(relief(wp + vec3(e, 0, 0), n, stone, fresh), relief(wp + vec3(0, e, 0), n, stone, fresh), relief(wp + vec3(0, 0, e), n, stone, fresh)) - h;
	vec3 nn = normalize(n - (g - n * dot(g, n)) * 2.2 * amp);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	EMISSION = sky_less_fill(sky, ALBEDO, NORMAL, VIEW, ROUGHNESS, vec3(0.0), VIEW_MATRIX);
}
