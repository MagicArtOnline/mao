shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
#include "in_world.gdshaderinc"
// All clothes in one draw. COLOR.r = slot, .g = second colour, .b = inside of the cloth. UV = along the weave in metres,
// UV2.x = metres to the nearest hem, UV2.y = metres to the nearest seam. CUSTOM0 = place on the average body.
uniform vec3 dye[8] : source_color;
uniform vec3 dye2[8] : source_color;
uniform vec4 kind[8]; // fabric, pattern, wear
// for clothes that were sewn and draped: UV are metres on the garment's sheet; its picture holds the lean of the fine folds and the light in them
uniform sampler2DArray folds : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 sheet[8]; // layer (below 0: none), metres
varying flat int slot;
varying vec3 home;
varying float open_sky;

void vertex() {
	slot = clamp(int(COLOR.r * 8.0), 0, 7);
	home = CUSTOM0.xyz;
}

// how the surface runs across the weave, in view space
void grain(vec3 at, vec2 uv, vec3 n, out vec3 t, out vec3 b) {
	vec3 px = dFdx(at), py = dFdy(at);
	vec2 ux = dFdx(uv), uy = dFdy(uv);
	float turn = sign(ux.x * uy.y - ux.y * uy.x);
	t = (px * uy.y - py * ux.y) * turn;
	b = (py * ux.x - px * uy.x) * turn;
	t = normalize(t - n * dot(t, n) + 1e-9);
	b = normalize(b - n * dot(b, n) - t * dot(b, t) + 1e-9);
}

float line(float v, float width, float px) {
	return 1.0 - smoothstep(width - px, width + px, abs(v));
}

// 0 linen, 1 twill, 2 fulled wool, 3 knit, 4 waxed cloth, 5 leather: returns height (m), sets shade and roughness
float weave(int fabric, vec2 p, float px, inout float shade, inout float rough) {
	float near = 1.0 - smoothstep(0.0004, 0.0016, px);
	if (fabric == 0) {
		float slub = noise3(vec3(p.x * 700.0, p.y * 40.0, 1.0)) * 0.5 + noise3(vec3(p.x * 40.0, p.y * 700.0, 5.0)) * 0.5;
		shade *= 0.90 + 0.20 * slub;
		rough = 0.86;
		return near * (sin(p.x * 3600.0) * sin(p.y * 3600.0)) * 0.00006 + (slub - 0.5) * 0.0002 * near;
	}
	if (fabric == 1) {
		float rib = sin((p.x + p.y) * 2600.0);
		shade *= mix(0.97, 0.94 + 0.08 * rib, near) * (0.96 + 0.08 * noise3(vec3(p * 260.0, 2.0)));
		rough = 0.80;
		return near * rib * 0.00009;
	}
	if (fabric == 2) {
		float fuzz = noise3(vec3(p * 420.0, 3.0)) * 0.6 + noise3(vec3(p * 900.0, 4.0)) * 0.4;
		shade *= 0.88 + 0.24 * fuzz;
		rough = 0.96;
		return near * (fuzz - 0.5) * 0.0004;
	}
	if (fabric == 3) {
		// rows of small v-shaped stitches
		vec2 q = p * vec2(200.0, 250.0);
		float column = fract(q.x) - 0.5, v = fract(q.y + abs(column) * 1.1);
		float stitch = smoothstep(0.0, 0.35, v) * smoothstep(1.0, 0.65, v) * smoothstep(0.5, 0.36, abs(column)) * smoothstep(0.0, 0.10, abs(column));
		float near_by = 1.0 - smoothstep(0.0010, 0.0032, px);
		shade *= mix(0.86, 0.68 + 0.42 * stitch, near_by);
		rough = 0.92;
		return near_by * stitch * 0.0009;
	}
	if (fabric == 4) {
		float crease = noise3(vec3(p * 34.0, 6.0)) * 0.6 + noise3(vec3(p * 90.0, 7.0)) * 0.4;
		float ridge = pow(1.0 - abs(crease - 0.5) * 2.0, 8.0);
		shade *= 0.90 + 0.12 * crease + 0.16 * ridge;
		rough = mix(0.50, 0.66, crease);
		return ridge * 0.00022 + near * sin(p.x * 3000.0) * sin(p.y * 3000.0) * 0.00002;
	}
	float grain = noise3(vec3(p * 480.0, 8.0)), broad = noise3(vec3(p * 26.0, 9.0));
	shade *= 0.86 + 0.20 * broad + 0.10 * grain * near;
	rough = mix(0.44, 0.62, broad);
	return near * (grain - 0.5) * 0.00022;
}

float pattern_of(int pattern, vec2 p, float edge, float px) {
	if (pattern == 1) return line(fract(p.x / 0.026) * 0.026 - 0.013, 0.0032, px);
	if (pattern == 2) {
		float a = line(fract(p.x / 0.044) * 0.044 - 0.022, 0.0075, px), b = line(fract(p.y / 0.044) * 0.044 - 0.022, 0.0075, px);
		return a * 0.5 + b * 0.5;
	}
	if (pattern == 3) {
		float column = fract(p.x / 0.022), up = column < 0.5 ? column : 1.0 - column;
		float zig = fract((p.y + up * 0.022) / 0.0065);
		return mix(0.5, smoothstep(0.42, 0.58, abs(zig - 0.5) * 2.0), 1.0 - smoothstep(0.0015, 0.004, px)) * 0.75;
	}
	if (pattern == 4) {
		vec2 q = p / vec2(0.026, 0.026);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		return 1.0 - smoothstep(0.0026 - px, 0.0026 + px, length(fract(q) - 0.5) * 0.026);
	}
	if (pattern == 5) return smoothstep(0.011 - px, 0.011 + px, edge) * smoothstep(0.034 + px, 0.034 - px, edge);
	return 0.0;
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	float px = max(length(dFdx(UV)), length(dFdy(UV)));
	px = min(px, 0.01);
	vec4 k = kind[slot];
	int fabric = int(k.x + 0.5);
	float shade = 1.0, rough = 0.85, height = 0.0, metal = 0.0;
	vec3 c = dye[slot], c2 = dye2[slot];
	float wear = k.z, blotch = noise3(home * 17.0) * 0.6 + noise3(home * 41.0) * 0.4;
	if (slot == 0) {
		rough = 0.85;
		shade = 0.94 + 0.08 * noise3(home * 500.0);
	} else if (slot == 7 && UV.x > 2.5) {
		// buckles and clasps: old brass, darker where it is not rubbed
		c = lin(vec3(0.62, 0.50, 0.30));
		shade = 0.7 + 0.45 * noise3(home * 300.0);
		rough = 0.38;
		metal = 0.75;
	} else if (slot == 7) {
		// a turned wooden or horn button with four holes
		vec2 h = abs(UV) - 0.20;
		shade = mix(1.0, 0.25, 1.0 - smoothstep(0.09, 0.13, length(h)));
		shade *= 0.9 + 0.2 * noise3(vec3(UV * vec2(3.0, 11.0), 2.0));
		rough = 0.45;
	} else if (slot == 6) {
		shade = 0.85 + 0.3 * noise3(vec3(home.xz * 60.0, home.y * 700.0));
		rough = 0.8;
		c = mix(c, lin(vec3(0.36, 0.31, 0.25)), 0.55 * wear);
	} else {
		height = weave(fabric, UV, px, shade, rough);
		int pattern = int(k.y + 0.5);
		float second = COLOR.g > 0.3 && pattern == 5 ? 1.0 : pattern_of(pattern, UV, UV2.x, px);
		if (pattern == 5 && COLOR.g < 0.3 && home.y > 0.40 && abs(home.x) < 0.19) second = 0.0; // no band round the neck, the collar has it
		c = mix(c, c2, second * 0.88);
		// a turned hem with a line of stitches, and seams
		float edge = UV2.x, thick = slot == 3 ? 0.018 : 0.011;
		if (slot != 5 && fabric != 3 && COLOR.g < 0.3) {
			float fold = smoothstep(thick + 0.0012, thick - 0.0004, edge);
			height += fold * 0.0009;
			float stitch = line(edge - thick * 0.82, 0.0006, px) * step(0.35, fract((UV.x + UV.y) * 210.0));
			shade *= 1.0 - 0.35 * stitch * (1.0 - smoothstep(0.0008, 0.0025, px)) - 0.10 * line(edge - thick, 0.0010, px);
			float seam = line(UV2.y, 0.0012, px);
			shade *= 1.0 - 0.28 * seam;
			height -= seam * 0.0008;
		}
		// wear: sun and rubbing on what stands out, dust from below, darker patches where hands go
		float rub = smoothstep(0.012, 0.0, edge) * 0.8 + 0.6 * exp(-pow((home.y + 0.36) / 0.05, 2.0)) * smoothstep(0.05, 0.12, home.z) + 0.35 * smoothstep(0.45, 0.8, blotch);
		c = mix(c, mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * 1.25 + 0.02, 0.45), clamp(rub * wear, 0.0, 1.0) * (0.55 + 0.45 * noise3(home * 260.0)));
		float dust = smoothstep(-0.45, -0.82, home.y + (blotch - 0.5) * 0.16) * wear;
		c = mix(c, lin(vec3(0.44, 0.38, 0.30)), dust * 0.55);
		c *= 1.0 - 0.18 * wear * smoothstep(0.52, 0.72, noise3(home * 9.0 + 4.0));
	}
	shade *= mix(1.0, 0.22, COLOR.b);
	if (!FRONT_FACING) shade *= 0.35;
	ALBEDO = c * shade;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = fabric >= 4 || slot == 7 ? 0.45 : 0.22;
	// short fibres catch light at the outline
	RIM = fabric == 2 || fabric == 3 ? 0.10 : 0.02;
	RIM_TINT = 0.8;
	vec3 n = NORMAL;
	if (sheet[slot].x >= 0.0 && COLOR.g < 0.3 && COLOR.b < 0.01) {
		vec3 fine = texture(folds, vec3(UV / sheet[slot].y, sheet[slot].x)).rgb, t, b;
		// folds are drawn a little deeper than they are, as the coarse surface under them has lost some of its own shape
		vec2 lean = clamp((fine.rg * 2.0 - 1.0) * 1.35, vec2(-0.9), vec2(0.9));
		grain(VERTEX, UV, n, t, b);
		n = normalize(t * lean.x + b * lean.y + n * sqrt(max(0.05, 1.0 - dot(lean, lean))));
		AO = fine.b;
		AO_LIGHT_AFFECT = 0.35;
	}
	NORMAL = bump(n, VERTEX, height);
	AO *= open_air((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
