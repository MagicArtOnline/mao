shader_type spatial;
render_mode cull_back;
#include "common.gdshaderinc"
#include "muscle.gdshaderinc"
#include "face.gdshaderinc"
#include "hair_on_skin.gdshaderinc"
// Skin. CUSTOM0 = place on the average body (m) and open sky; COLOR = lips, nails (on the head: wet edge of the lids), ears, arm; UV = scalp field (m), beard field (below 0: brow).
// Every painted detail is placed by CUSTOM0.xyz, so it follows all body shapes and movement. Pictures (tools/blender/skin.py):
// "fine" repeats every 4 cm (slope across, slope down, hollow); "face" is the front of the average face (creases, blood, oil,
// pores or the folds of the lips).
uniform vec3 skin : source_color = vec3(0.76, 0.55, 0.42);
uniform vec3 blood : source_color = vec3(0.72, 0.30, 0.26);
uniform vec3 lips : source_color = vec3(0.62, 0.36, 0.32);
uniform vec3 palm : source_color = vec3(0.80, 0.60, 0.50);
uniform vec3 hair : source_color = vec3(0.12, 0.08, 0.06);
uniform vec3 beard : source_color = vec3(0.12, 0.08, 0.06);
uniform sampler2D fine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face : filter_linear_mipmap, repeat_disable;
uniform float texture_depth = 0.5; // smooth to rough skin
uniform float flush = 0.4;
uniform float freckles = 0.0;
uniform float shine = 0.4;
uniform float lines = 0.3;
uniform float darkness = 0.3;
uniform float scalp_cover = 0.0; // 1: hair colour on the scalp under the hair, 0: bare
uniform vec4 beard_cover = vec4(0.0); // painted shade of the beard on the upper lip, chin, jaw, and beside the ear
uniform float brow_cover = 0.8;
uniform bool first_person = false; // hides the head
// marks: up to 8 pictures wrapped round a limb. Placed by model/MarkPlacer.cs.
uniform sampler2DArray designs : filter_linear_mipmap, repeat_disable;
uniform int mark_count = 0;
uniform mat4 mark_frame[8];
uniform vec4 mark_shape[8]; // radius of the limb (below 0: not on an arm), size, turn, kind (0 ink, 1 scar)
uniform vec4 mark_ink[8]; // colour, strength
varying vec3 home;
varying float sky;
varying vec3 facing; // the average body's own direction, roughly: which way to lay the repeating picture
varying vec3 soft_normal; // without pores and lines: light inside the skin does not see them
varying float thin; // ears let light through
varying float kind; // 0 skin, 1 gums and walls of the mouth, 2 tongue, 3 teeth

void vertex() {
	home = CUSTOM0.xyz;
	sky = CUSTOM0.w;
	thin = COLOR.b;
	kind = max(UV2.y, 0.0);
	if (UV2.x >= 0.0) {
		int point = int(UV2.x + 0.5);
		vec3 rest = (head_back * vec4(VERTEX, 1.0)).xyz, moved = rest + face_move(point, UV2.y < 0.0 ? -UV2.y : 1.0);
		if (kind < 0.5) moved = over_eye(rest, moved);
		VERTEX += mat3(head_now) * (moved - rest);
		NORMAL = normalize(NORMAL + mat3(head_now) * face_turn(point));
	}
	facing = NORMAL;
}

// Slopes of the fine skin in metres per metre along the axes of the average body, and its hollows in w.
vec4 fine_skin(vec3 p) {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 x = texture(fine, p.zy * 25.0).xyz, y = texture(fine, p.xz * 25.0).xyz, z = texture(fine, p.xy * 25.0).xyz;
	vec2 sx = (x.xy - 0.5) * 2.0, sy = (y.xy - 0.5) * 2.0, sz = (z.xy - 0.5) * 2.0;
	return vec4(vec3(0.0, sx.y, sx.x) * w.x + vec3(sy.x, 0.0, sy.y) * w.y + vec3(sz.xy, 0.0) * w.z, dot(w, vec3(x.z, y.z, z.z)));
}

void fragment() {
	vec3 p = home;
	if (first_person && p.y > 0.60 && abs(p.x) < 0.11) discard;
	if (kind > 0.5) {
		bool tooth = kind > 2.5;
		float spots = noise3(p * 900.0), front = smoothstep(0.116, 0.146, p.z);
		vec3 wet_skin = mix(blood, vec3(0.45, 0.11, 0.10), 0.5) * mix(0.85, 1.08, spots) * mix(vec3(0.95), vec3(1.45, 1.45, 1.40), smoothstep(1.0, 2.0, kind));
		// light that reaches the side teeth has come off red flesh
		ALBEDO = (tooth ? mix(vec3(0.42, 0.24, 0.20), vec3(1.0), front) * lin(vec3(0.95, 0.89, 0.79)) * mix(0.95, 1.03, spots) : wet_skin) * mix(0.10, 1.0, smoothstep(0.0, 0.75, sky)) * mix(0.12, 1.0, smoothstep(0.080, 0.125, p.z)); // the throat is dark
		AO = sky * mix(0.12, 1.0, front);
		AO_LIGHT_AFFECT = 0.7;
		ROUGHNESS = tooth ? 0.30 : 0.38;
		SPECULAR = (tooth ? 0.3 : 0.5) * sky;
		soft_normal = normalize(NORMAL);
	} else {
	float px = max(length(dFdx(p)), length(dFdy(p)));
	bool head = p.y > 0.60 && abs(p.x) < 0.10;
	float cloud = noise3(p * 38.0) * 0.6 + noise3(p * 95.0) * 0.4, wide_cloud = noise3(p * 17.0 + 3.0);
	// skin is never one colour: patches with more or less blood, and more or less pigment
	vec3 c = skin * mix(vec3(0.95, 0.90, 0.89), vec3(1.03, 1.05, 1.05), cloud) * mix(vec3(1.03, 0.98, 0.95), vec3(0.98, 1.01, 1.02), wide_cloud);
	float height = 0.0;
	vec4 drawn = vec4(0.0, 0.0, 0.0, 0.35); // creases, blood, oil, pores
	if (head) drawn = mix(drawn, texture(face, vec2((p.x + 0.10) / 0.20, (0.81 - p.y) / 0.22)), smoothstep(0.055, 0.085, p.z));

	// blood near the surface: cheeks, nose, ears, chin, knuckles, elbows, knees
	float warm = COLOR.b * 0.75 + drawn.g * 1.15;
	warm += smoothstep(0.42, 0.47, abs(p.x)) * (0.25 + 0.3 * noise3(p * 90.0));
	c = mix(c, blood, clamp(warm * flush * mix(0.80, 0.55, darkness), 0.0, 0.7));
	float cells = 0.0;
	if (freckles > 0.0) {
		float where = head ? smoothstep(0.66, 0.70, p.y) * smoothstep(0.775, 0.735, p.y) * smoothstep(0.08, 0.11, p.z) : 0.35 * smoothstep(0.40, 0.5, noise3(p * 14.0));
		for (int layer = 0; layer < 2; layer++) {
			vec3 q = p * (layer == 0 ? 330.0 : 560.0) + float(layer) * 7.7;
			vec3 cell = floor(q);
			float on = step(1.0 - 0.36 * freckles, hash13(cell + 3.0));
			vec3 centre = vec3(hash13(cell), hash13(cell + 11.0), hash13(cell + 23.0)) * 0.5 + 0.25;
			float big = 0.14 + 0.22 * hash13(cell + 31.0);
			cells = max(cells, on * (1.0 - smoothstep(big * 0.3, big, length(fract(q) - centre) + (cloud - 0.5) * 0.2)) * where * (0.35 + 0.65 * hash13(cell + 41.0)));
		}
		cells *= 1.0 - smoothstep(0.0012, 0.004, px) * 0.6;
		c = mix(c, c * mix(vec3(0.60, 0.42, 0.30), vec3(0.62, 0.55, 0.5), darkness), cells * 0.7);
	}
	if (head && lines > 0.0) {
		float crease = drawn.r * lines;
		height -= crease * 0.00055;
		c *= mix(vec3(1.0), vec3(0.76, 0.68, 0.66), crease * 0.55);
	}

	if (muscle != vec3(0.0) && !head) {
		float m = relief(p);
		height += m;
		c *= 1.0 + clamp(m * 32.0, -0.16, 0.05); // furrows get less light than a normal alone can show
	}

	float lip = smoothstep(0.22, 0.92, COLOR.r + (noise3(p * vec3(500.0, 300.0, 500.0)) - 0.5) * 0.22);
	float rough = mix(0.66, 0.44, shine) + (cloud - 0.5) * 0.10 - drawn.b * mix(0.06, 0.20, shine);
	if (lip > 0.0) {
		float folds = drawn.a, seam = smoothstep(0.0030, 0.0003, abs(p.y - 0.6605 - 0.0006 * cos(p.x * 260.0)));
		c = mix(c, lips * mix(0.84, 1.07, folds) * mix(0.95, 1.05, cloud), lip * 0.80);
		c *= 1.0 - 0.50 * lip * seam;
		rough = mix(rough, 0.42, lip);
		height += lip * folds * 0.00016;
	}
	float nail = head ? 0.0 : smoothstep(0.45, 0.6, COLOR.g), wet_edge = head ? COLOR.g : 0.0;
	c = mix(c, mix(c, blood, 0.45), wet_edge);
	rough = mix(rough, 0.16, wet_edge * wet_edge);
	c = mix(c, mix(c, palm, 0.7) * 1.06, nail);
	rough = mix(rough, 0.28, nail);

	// pores and small folds: strongest near, on nose and cheeks, and by the skin texture slider
	float near = 1.0 - smoothstep(0.0003, 0.0011, px);
	vec4 pores = vec4(0.0);
	if (px < 0.0014) {
		pores = fine_skin(p);
		float much = mix(0.25, 1.75, texture_depth) * mix(0.35 + drawn.a, 0.25, lip) * (1.0 - wet_edge) * (1.0 - 0.8 * nail) * (1.0 - smoothstep(0.0007, 0.0014, px));
		float hollow = clamp((0.80 - pores.w) * 2.0, 0.0, 1.0) * much;
		c *= mix(vec3(1.0), vec3(0.88, 0.80, 0.78), hollow * 0.5);
		rough += hollow * 0.10;
		pores.xyz *= much;
	}

	// ink and scars
	for (int i = 0; i < mark_count; i++) {
		if ((mark_shape[i].x > 0.0) != (COLOR.a > 0.5)) continue;
		vec3 q = (mark_frame[i] * vec4(p, 1.0)).xyz; // x round the limb's front, y along, z out of the limb's axis
		float limb = abs(mark_shape[i].x), around = atan(q.x, q.z) * limb, cs = cos(mark_shape[i].z), sn = sin(mark_shape[i].z);
		vec2 uv = mat2(vec2(cs, sn), vec2(-sn, cs)) * vec2(around, -q.y) / mark_shape[i].y + 0.5;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))) || length(q.xz) > limb * 1.6 + 0.012) continue;
		float lod = log2(max(px / mark_shape[i].y * 128.0, 1.0)); // from the skin, so the seam of the angle does not show
		float ink = textureLod(designs, vec3(uv, float(i)), lod).r;
		if (mark_shape[i].w < 0.5) {
			float uneven = mix(1.0, 0.72 + 0.5 * noise3(p * 700.0), 1.0 - mark_ink[i].a);
			c = mix(c, c * lin(mark_ink[i].rgb) * 1.5 + lin(mark_ink[i].rgb) * 0.12, clamp(ink * mark_ink[i].a * uneven, 0.0, 0.96));
		} else {
			c = mix(c, mix(c * 1.18 + 0.02, blood * 0.8 + c * 0.35, mark_ink[i].a), ink * 0.75);
			height += ink * 0.0005;
			rough = mix(rough, 0.34, ink * 0.7);
		}
	}

	// hair that is only painted: scalp under the hair, and the shade under a beard
	float dots = noise3(p * vec3(2500.0, 1500.0, 2500.0));
	float root = under_hair(UV.x, noise3(p * 420.0), dots);
	// under hair the scalp lies in shade and does not shine, so gaps between locks read as depth
	float pale = clamp(dot(hair, vec3(0.3, 0.6, 0.1)) * 4.0, 0.0, 1.0); // light hair lets light down to the scalp
	c = mix(c, hair * mix(mix(0.35, 0.65, pale), mix(0.75, 1.0, pale), dots), root * scalp_cover * (0.75 + 0.25 * dots));
	rough = mix(rough, 1.0, root * scalp_cover);
	float side = abs(p.x), beside_ear = smoothstep(0.050, 0.060, side) * smoothstep(0.645, 0.655, p.y), upper = smoothstep(0.660, 0.664, p.y) * (1.0 - smoothstep(0.032, 0.036, side));
	float chin = (1.0 - smoothstep(0.020, 0.030, side)) * (1.0 - upper);
	float brow = max(-UV.y, 0.0) * brow_cover;
	c = mix(c, mix(c, beard * 0.5, 0.88), smoothstep(0.05, 0.70, brow + (noise3(p * vec3(1500.0, 700.0, 900.0)) - 0.5) * 0.35 * brow) * 0.85);
	rough = mix(rough, 0.75, brow * 0.6);
	float stubble = max(UV.y, 0.0) * mix(mix(mix(beard_cover.z, beard_cover.y, chin), beard_cover.x, upper), beard_cover.w, beside_ear);
	c = mix(c, mix(c, beard, 0.72), stubble * mix(0.42, smoothstep(0.38, 0.75, dots), near * 0.75));
	rough = mix(rough, 0.75, stubble * 0.6);

	ALBEDO = c * mix(0.62, 1.0, smoothstep(0.05, 0.62, sky));
	AO = mix(0.35, 1.0, sky);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = rough;
	SPECULAR = 0.42;
	soft_normal = normalize(NORMAL);
	NORMAL = bump_by(NORMAL, VERTEX, dFdx(height) + dot(pores.xyz, dFdx(p)), dFdy(height) + dot(pores.xyz, dFdy(p)));
	}
}

// Soft shading: light goes into the skin and comes out beside, red furthest. Red light is therefore lit by the smooth surface and
// reaches past the edge of shadow; blue light sees every pore.
void light() {
	float nl = dot(NORMAL, LIGHT), smooth_nl = dot(soft_normal, LIGHT);
	vec3 wet = vec3(mix(nl, smooth_nl, 0.85), mix(nl, smooth_nl, 0.45), mix(nl, smooth_nl, 0.25));
	vec3 width = mix(vec3(0.30, 0.13, 0.09), vec3(0.20, 0.11, 0.08), darkness);
	vec3 soft = clamp((wet + width) / ((1.0 + width) * (1.0 + width)), 0.0, 1.0);
	vec3 shade = mix(vec3(ATTENUATION), pow(vec3(ATTENUATION), vec3(0.70, 1.0, 1.08)), 0.7);
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 4.0) * thin * 0.28;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (soft * shade + vec3(0.9, 0.22, 0.12) * through * ATTENUATION);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// two shines: the dry skin itself, broad, and the thin film of oil on it, sharper
	float lit = clamp(nl, 0.0, 1.0), sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float a = ROUGHNESS * ROUGHNESS * (i == 0 ? 1.35 : 0.50), a2 = a * a;
		float d = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0)), g = 0.25 / mix(max(lit * nv, 0.05), 1.0, a);
		sum += (i == 0 ? 0.72 : 0.28) * d * g;
	}
	float f = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * min(sum * f, 4.0) * SPECULAR_AMOUNT;
}
