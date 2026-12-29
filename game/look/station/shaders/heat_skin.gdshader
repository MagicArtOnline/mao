shader_type spatial;
render_mode blend_mix, depth_draw_never;
#include "res://look/reading/dead.gdshaderinc"
// Heat over any surface: the same mesh drawn once more on top of its own material, and only while it is warm. What the surface does
// follows what the thing is made of. heat follows the coarse band only (0 cool, about 0.4 warm, 1 hot).
#include "surface.gdshaderinc"
#include "sky_lit.gdshaderinc"
// 0 stone: glows in cracks. 1 wood: chars from the touch outwards, embers along the edge of the char. 2 metal: glows as a whole, dull
// red to orange. 3 clay: darkens, and glows faintly where it is hottest. 4 cloth: scorches brown, black in the middle, a thin
// smouldering line between
uniform int kind = 0;
uniform float heat = 0.0;
// 1 on the one thing that is being read: it keeps its colour while the world goes grey
uniform float keep = 0.0;
// where the heat came in, in the mesh's own space, and how far it spreads from there
uniform vec3 touch = vec3(0.0);
uniform float reach = 0.4;
varying vec3 op;
varying vec3 on;
varying float sky;

void vertex() {
	op = VERTEX;
	on = NORMAL;
	sky = sky_at((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz) * 0.3);
}

// A line of light where a field crosses a level, broken up by noise.
float rim(float field, float level, float wide, float broken) {
	return exp(-pow((field - level) / wide, 2.0)) * smoothstep(0.36, 0.60, broken);
}

void fragment() {
	vec3 n = normalize(on);
	float fine = tri_noise(op, n, 1.7);
	float grit = tri_noise(op + 5.3, n, 5.0);
	float slow = tri_noise(op + 1.9, n, 0.55);
	float d = distance(op, touch) / reach;
	float near = exp(-pow(d / mix(0.7, 1.15, heat), 2.0));
	float hot = smoothstep(0.55, 1.0, heat);
	// a ragged front: 1 at the touch, 0 where the heat has not come
	float front = clamp(near + (slow - 0.5) * 0.9 * smoothstep(0.0, 0.3, near) + (fine - 0.5) * 0.35 * smoothstep(0.0, 0.3, near), 0.0, 1.0);
	vec3 skin = lin(vec3(0.15, 0.12, 0.11));
	float cover = 0.0;
	float q = 0.0;                  // how strongly it glows
	float rough = 0.92;
	if (kind == 1) {
		float brown = smoothstep(0.12, 0.45, front);
		float black = smoothstep(0.34, 0.48, front) * hot;
		// char breaks into small scales, with some pale ash on them
		float scale = smoothstep(0.02, 0.09, abs(tri_noise(op + 2.7, n, 1.3) - 0.5));
		skin = mix(lin(vec3(0.25, 0.15, 0.09)), lin(vec3(0.17, 0.15, 0.14)) * (0.5 + 0.5 * scale), black);
		skin = mix(skin, lin(vec3(0.42, 0.40, 0.38)), black * smoothstep(0.62, 0.78, grit) * 0.35);
		cover = max(brown * mix(0.35, 0.75, smoothstep(0.0, 0.5, heat)) * smoothstep(0.0, 0.3, heat), black * 0.96);
		q = rim(front, 0.40, 0.045, fine * 0.6 + grit * 0.4) * hot * 0.95 + (1.0 - scale) * black * smoothstep(0.55, 0.95, near) * 0.32;
	} else if (kind == 2) {
		float whole = exp(-pow(d / 1.9, 2.0));
		// scale on the metal shows as darker flecks; the side that took the heat is the brighter one
		q = whole * hot * mix(0.30, 0.74, near) * (0.86 + 0.28 * fine) + whole * smoothstep(0.1, 0.45, heat) * 0.07;
		skin = lin(vec3(0.17, 0.12, 0.12));
		cover = whole * smoothstep(0.0, 0.8, heat) * 0.55;
		rough = 0.6;
	} else if (kind == 3) {
		skin = mix(lin(vec3(0.27, 0.15, 0.11)), lin(vec3(0.13, 0.085, 0.075)), front * hot);
		cover = smoothstep(0.05, 0.75, front) * mix(0.45, 0.82, hot) * smoothstep(0.0, 0.35, heat);
		q = smoothstep(0.72, 1.0, near) * hot * (0.10 + 0.14 * fine);
	} else if (kind == 4) {
		float brown = smoothstep(0.08, 0.42, front);
		float black = smoothstep(0.52, 0.60, front) * hot;
		skin = mix(mix(lin(vec3(0.40, 0.26, 0.13)), lin(vec3(0.17, 0.10, 0.065)), smoothstep(0.25, 0.55, front) * mix(0.25, 1.0, hot)), lin(vec3(0.05, 0.047, 0.047)), black);
		cover = max(brown * mix(0.55, 0.85, hot) * smoothstep(0.0, 0.4, heat), black);
		q = rim(front, 0.55, 0.022, grit * 0.6 + fine * 0.4) * hot * 0.8;
	} else {
		float bend = tri_noise(op, n, 0.8) - 0.5;
		float crack = smoothstep(0.030, 0.004, abs(tri_noise(op + bend * 0.12 + 3.1, n, 0.42) - 0.5));
		q = crack * near * heat * 1.3 + near * hot * fine * 0.35;
		cover = near * heat * 0.70 * (0.7 + 0.5 * fine);
	}
	q = clamp(q, 0.0, 1.0);
	vec3 ember = mix(vec3(0.42, 0.035, 0.006), vec3(1.0, 0.24, 0.035), smoothstep(0.18, 0.65, q));
	ember = mix(ember, vec3(1.0, 0.62, 0.26), smoothstep(0.75, 1.0, q));
	if (kind == 2) {
		// thick iron does not reach white here: deep red, then orange only on the side that took the heat
		ember = mix(vec3(0.30, 0.012, 0.003), vec3(0.85, 0.13, 0.012), smoothstep(0.15, 0.50, q));
		ember = mix(ember, vec3(1.0, 0.36, 0.05), smoothstep(0.50, 0.85, q)) * 0.62;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION = drained(ember * q * 1.8, keep);
#else
	EMISSION = drained(ember * q * (kind == 2 ? 0.8 : mix(1.6, 2.4, heat)), keep);
#endif
	ALBEDO = drained(skin, keep);
	ROUGHNESS = rough;
	AO = sky_ambient(sky);
	lit_sky = sky;
	lit_specular = SPECULAR;
	ALPHA = clamp(cover + q * (kind == 2 ? 0.6 : 1.0), 0.0, 0.97);
}
