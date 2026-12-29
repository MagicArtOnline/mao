shader_type spatial;
render_mode cull_back;
#include "common.gdshaderinc"
#include "in_world.gdshaderinc"
#include "muscle.gdshaderinc"
#include "face.gdshaderinc"
#include "hair_on_skin.gdshaderinc"
#include "hand.gdshaderinc"
// Skin. CUSTOM0 = place on the average body (m) and open sky; COLOR = lips, nails (on the head: wet edge of the lids), ears, arm; UV = scalp field (m), beard field (below 0: brow).
// Every painted detail is placed by CUSTOM0.xyz, so it follows all body shapes and movement. Pictures (tools/character/bake_skin.py):
// skin_* repeat over the whole body: fine = slopes of the net of furrows and of pores, grain = hollows of both, freckles, shaved
// hairs, mottle = blood, pigment, slopes of small lumps. head_* are the average head unrolled: tone = blood, pigment, shine, pores;
// form = small relief, roundness, open sky, share of pores; lines = furrows of forehead, frown, eyes, smile.
// Colour is never painted as a colour: blood and pigment darken the person's own skin, so one set serves every tone.
uniform vec3 skin : source_color = vec3(0.76, 0.55, 0.42);
uniform vec3 blood : source_color = vec3(0.72, 0.30, 0.26);
uniform vec3 lips : source_color = vec3(0.62, 0.36, 0.32);
uniform vec3 palm : source_color = vec3(0.80, 0.60, 0.50);
uniform vec3 hair : source_color = vec3(0.12, 0.08, 0.06);
uniform vec3 beard : source_color = vec3(0.12, 0.08, 0.06);
uniform sampler2D skin_fine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_mottle : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D head_tone : filter_linear_mipmap, repeat_enable;
uniform sampler2D head_form : filter_linear_mipmap, repeat_enable;
uniform sampler2D head_lines : filter_linear_mipmap, repeat_enable;
uniform vec3 person = vec3(0.0); // moves patches, freckles and moles, so that no two people share them
uniform float texture_depth = 0.5; // smooth to rough skin
uniform float flush = 0.4;
uniform float freckles = 0.0;
uniform float shine = 0.4;
// furrows of forehead, frown, eyes, smile: what the years left, and what the left and the right half of the face do now
uniform vec4 lines = vec4(0.3);
uniform vec4 lines_left = vec4(0.0);
uniform vec4 lines_right = vec4(0.0);
uniform float lines_give = 0.7; // how deep this skin folds
uniform vec2 lines_nose = vec2(0.0); // left, right: the nose drawn up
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
varying float open_sky;
varying vec3 facing; // the average body's own direction, roughly: which way to lay the repeating picture
varying vec3 soft_normal; // without pores and lines: light inside the skin does not see them
varying float thin; // ears let light through
varying float kind; // 0 skin, 1 gums and walls of the mouth, 2 tongue, 3 teeth
varying vec3 spread; // how far round an edge red, green and blue light come out of the skin, as a change of the angle's cosine
varying float glint; // how much light finds its way to this place
const float AXIS = 0.045, LOW = 0.575, TOP = 0.855; // the unrolled head, as in tools/character/skin/surface.py
const float EVEN = 0.3; // head_lines where there is no furrow
// In shade much of the light has already been in skin once: shade is warmer than the air's own light would make it. Direct light takes this back.
const vec3 SHADE_WARMTH = vec3(1.20, 0.96, 0.80);
const vec3 REACH = vec3(0.0042, 0.0015, 0.0008); // metres light travels in skin, by colour

void vertex() {
	home = CUSTOM0.xyz;
	open_sky = CUSTOM0.w;
	thin = COLOR.b;
	kind = max(UV2.y, 0.0);
	if (UV2.x >= 0.0) {
		int point = int(UV2.x + 0.5);
		vec3 rest = (head_back * vec4(VERTEX, 1.0)).xyz, moved = rest + face_move(point, UV2.y < 0.0 ? -UV2.y : 1.0);
		if (kind < 0.5) moved = over_eye(rest, moved);
		VERTEX += mat3(head_now) * (moved - rest);
		NORMAL = normalize(NORMAL + mat3(head_now) * face_turn(point));
		// teeth are rounder than their few points: half of the direction comes from the arch they stand in
		if (kind > 2.5) NORMAL = normalize(NORMAL + mat3(head_now) * normalize(vec3(home.x, 0.0, home.z - 0.095)) * 1.2);
	}
	facing = NORMAL;
}

vec3 sides() {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

// A repeating picture laid on from three sides.
vec4 all_round(sampler2D picture, vec3 p, vec3 w) {
	return texture(picture, p.zy) * w.x + texture(picture, p.xz) * w.y + texture(picture, p.xy) * w.z;
}

// The same for slopes: metres per metre along the axes of the average body.
vec3 slopes(vec2 x, vec2 y, vec2 z, vec3 w) {
	x -= 0.5; y -= 0.5; z -= 0.5;
	return (vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.xy, 0.0) * w.z) * 2.0;
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	vec3 p = home;
	if (first_person && !IN_SHADOW_PASS && p.y > 0.60 && abs(p.x) < 0.11) discard;
	if (kind > 0.5) {
		bool tooth = kind > 2.5;
		float spots = noise3(p * 900.0), front = smoothstep(0.112, 0.148, p.z);
		vec3 wet_skin = mix(blood, vec3(0.45, 0.11, 0.10), 0.5) * mix(0.85, 1.08, spots) * mix(vec3(0.95), vec3(1.45, 1.45, 1.40), smoothstep(1.0, 2.0, kind));
		if (kind < 1.5) wet_skin *= mix(1.0, 0.30, smoothstep(0.014, 0.024, abs(p.x))); // the walls behind the corners of the mouth
		// light that reaches the side teeth has come off red flesh
		ALBEDO = (tooth ? mix(vec3(0.42, 0.24, 0.20), vec3(1.0), front) * lin(vec3(0.88, 0.80, 0.67)) * mix(0.95, 1.03, spots) : wet_skin) * mix(0.10, 1.0, smoothstep(0.0, 0.75, open_sky)) * mix(0.12, 1.0, smoothstep(0.080, 0.125, p.z)); // the throat is dark
		AO = open_sky * mix(0.12, 1.0, front);
		AO_LIGHT_AFFECT = 0.7;
		ROUGHNESS = tooth ? 0.30 : 0.38;
		SPECULAR = (tooth ? 0.3 : 0.5) * open_sky;
		soft_normal = normalize(NORMAL);
		spread = tooth ? vec3(0.10) : vec3(0.35, 0.15, 0.10);
		glint = 1.0;
	} else {
	float px = max(length(dFdx(p)), length(dFdy(p)));
	bool head = p.y > LOW + 0.005 && abs(p.x) < 0.11;
	vec3 w = sides(), q = p + person * 0.16;
	vec4 mx = texture(skin_mottle, q.zy * 6.25), my = texture(skin_mottle, q.xz * 6.25), mz = texture(skin_mottle, q.xy * 6.25);
	vec4 mottle = mx * w.x + my * w.y + mz * w.z;
	vec4 tone = vec4(0.0, 0.5, 0.16, 0.35), form = vec4(0.5, 0.24, 1.0, 0.0), furrows = vec4(EVEN), deep = vec4(0.0);
	vec2 bent = vec2(0.0); // slope of the head's own relief, per pixel across and down
	if (head) {
		vec2 at = vec2(atan(p.x, p.z - AXIS) / TAU + 0.5, (TOP - p.y) / (TOP - LOW));
		float lod = max(log2(px / 0.00028), 0.0), on = smoothstep(LOW + 0.005, LOW + 0.02, p.y);
		tone = mix(tone, textureLod(head_tone, at, lod), on);
		form = mix(form, textureLod(head_form, at, lod), on);
		furrows = mix(furrows, textureLod(head_lines, at, lod), on);
		float left = smoothstep(-0.003, 0.003, p.x);
		deep = lines + mix(lines_right, lines_left, left) * lines_give;
		if (p.y < 0.70) deep.x = lines.x;
		deep.y = mix(lines.y * 0.35 + mix(lines_nose.y, lines_nose.x, left) * lines_give, deep.y, smoothstep(0.7365, 0.7420, p.y));
		deep *= on;
		// neighbours in the picture, not on the screen: so furrows stay smooth very near
		vec2 step_ = exp2(lod) / vec2(textureSize(head_lines, 0));
		vec4 beside = textureLod(head_lines, at + vec2(step_.x, 0.0), lod) - textureLod(head_lines, at - vec2(step_.x, 0.0), lod);
		vec4 under = textureLod(head_lines, at + vec2(0.0, step_.y), lod) - textureLod(head_lines, at - vec2(0.0, step_.y), lod);
		vec2 rise = -vec2(dot(beside, deep), dot(under, deep)) / (1.0 - EVEN) * 0.00105;
		rise += on * 0.0003 * vec2(textureLod(head_form, at + vec2(step_.x, 0.0), lod).r - textureLod(head_form, at - vec2(step_.x, 0.0), lod).r,
			textureLod(head_form, at + vec2(0.0, step_.y), lod).r - textureLod(head_form, at - vec2(0.0, step_.y), lod).r);
		rise /= 2.0 * step_;
		// at the back of the head the picture closes; there is nothing to see there
		vec2 ax = dFdx(at), ay = dFdy(at);
		if (abs(ax.x) + abs(ay.x) < 0.5) bent = vec2(dot(rise, ax), dot(rise, ay));
	}
	float round_ = form.g * form.g * 250.0, open_ = min(open_sky, form.b), height = 0.0;

	// blood near the surface: cheeks, nose, ears, lids, chin, knuckles and fingertips, knees and toes
	vec3 toward = normalize(facing);
	vec4 hands = vec4(0.5, 0.0, 0.0, 0.0);
	if (!head && p.y < 0.36 && p.y > 0.0) hands = hand_paint(p, toward, px, bent);
	bool foot = p.y < -0.70;
	float knee = head ? 0.0 : smoothstep(0.075, 0.0, abs(p.y + 0.37)) * smoothstep(0.1, 0.7, toward.z), toes = foot ? smoothstep(0.10, 0.17, p.z) : 0.0;
	float joints = hands.g + (0.20 * knee + 0.45 * toes) * (0.5 + mottle.r);
	float inside = max(hands.b, foot ? smoothstep(-0.25, -0.75, toward.y) * smoothstep(-0.785, -0.80, p.y) : 0.0);
	vec3 own = mix(skin, palm, inside * 0.80);
	float red = flush * (0.72 * tone.r + joints + 0.35 * (head ? 0.0 : COLOR.b)) + (mottle.r - 0.5) * (0.22 + 0.36 * flush);
	vec3 c = own * pow(blood / max(own, vec3(0.001)), vec3(clamp(red, -0.35, 1.2)));
	float brown = (tone.g - 0.5) * 2.2 + (mottle.g - 0.5) * 0.45 + hands.g * 0.35 * (1.0 - inside) + 0.12 * knee;
	c *= tint(pow(mix(vec3(0.68, 0.54, 0.44), vec3(0.56, 0.50, 0.47), darkness), vec3(brown)));

	if (freckles > 0.0) {
		float where = head ? 0.35 + 0.65 * smoothstep(0.66, 0.70, p.y) * smoothstep(0.775, 0.735, p.y) * smoothstep(0.08, 0.11, p.z) : 0.55 * smoothstep(0.35, 0.6, mottle.g) * (1.0 - inside);
		float rank = all_round(skin_grain, q * 13.0, w).b, first = 0.95 - 0.95 * freckles * where;
		float spots = smoothstep(first, first + 0.45, rank) * (0.35 + 0.65 * rank);
		c *= tint(mix(vec3(1.0), mix(vec3(0.62, 0.42, 0.30), vec3(0.60, 0.52, 0.47), darkness), spots * 0.85));
	}
	{ // a few moles, different on every person
		vec3 cell = floor(q * 48.0), centre = vec3(hash13(cell + 5.0), hash13(cell + 15.0), hash13(cell + 27.0)) * 0.7 + 0.15;
		float big = 0.022 + 0.040 * pow(hash13(cell + 37.0), 2.0), far = length(fract(q * 48.0) - centre) + (mottle.g - 0.5) * 0.02;
		float mole = step(0.945, hash13(cell + 45.0)) * (1.0 - smoothstep(big * 0.55, big, far)) * (1.0 - COLOR.r) * (1.0 - inside);
		c = mix(c, c * tint(mix(vec3(0.42, 0.27, 0.20), vec3(0.45, 0.40, 0.38), darkness)), mole * 0.85);
		height += mole * 0.00012;
	}

	float furrow = dot((furrows - EVEN) / (1.0 - EVEN), deep);
	c *= tint(pow(mix(vec3(0.62, 0.50, 0.45), vec3(0.50, 0.43, 0.41), darkness), vec3(clamp(furrow, 0.0, 1.2) * 0.30)));

	if (muscle != vec3(0.0) && !head) {
		float m = relief(p);
		height += m;
		c *= 1.0 + clamp(m * 32.0, -0.16, 0.05); // furrows get less light than a normal alone can show
	}

	// shine: a film of oil on nose, forehead, lids and chin over drier skin
	float rough = mix(0.55, 0.40, shine) - (tone.b - 0.34) * mix(0.24, 0.40, shine) + (mottle.g - 0.5) * 0.10;
	float lip = smoothstep(0.18, 0.95, COLOR.r + (mottle.r - 0.5) * 0.35);
	if (lip > 0.0) {
		float fold = clamp(0.5 - form.r, 0.0, 0.5) * 2.0;
		vec3 l = lips * tint(mix(vec3(0.94, 0.88, 0.88), vec3(1.05, 1.09, 1.09), mottle.r) * mix(vec3(1.0), vec3(0.80, 0.70, 0.70), fold));
		c = mix(c, l, lip * 0.86);
		rough = mix(rough, 0.36 + 0.14 * fold + (mottle.g - 0.5) * 0.16, lip);
	}
	float nail = foot ? smoothstep(0.45, 0.6, COLOR.g) : smoothstep(0.15, 0.45, hands.a), wet_edge = head ? COLOR.g : 0.0;
	c = mix(c, mix(c, blood, 0.5), wet_edge);
	rough = mix(rough, 0.18, wet_edge * wet_edge);
	// a nail shows the blood of its bed; the moon at its base and the end that has grown out are pale
	vec3 bed = mix(palm, palm * pow(blood / max(palm, vec3(0.001)), vec3(0.28)), foot ? 0.8 : smoothstep(0.0, 0.4, hands.g));
	c = mix(c, mix(bed, lin(vec3(0.86, 0.80, 0.72)), smoothstep(0.70, 0.95, hands.a) * 0.6), nail * 0.85);
	rough = mix(rough, 0.34, nail);

	// lumps of a millimetre or two are what breaks up the shine at arm's length; the net of furrows and the pores show only near
	// where the skin of the head is sewn to the body it is stretched over the pictures; there they would show as stripes
	float stretched = length(cross(dFdx(p), dFdy(p))) / max(length(cross(dFdx(VERTEX), dFdy(VERTEX))), 1e-12);
	float smooth_part = smoothstep(0.15, 0.6, stretched) * (1.0 - wet_edge) * (1.0 - 0.9 * nail);
	vec3 slope = slopes(mx.ba, my.ba, mz.ba, w) * 0.25 * mix(0.5, 1.6, texture_depth) * mix(0.55 + 0.75 * tone.a, 0.35, lip) * smooth_part;
	float near = 1.0 - smoothstep(0.0003, 0.0011, px);
	vec4 grain = vec4(0.0);
	if (px < 0.0014) {
		vec4 x = texture(skin_fine, q.zy * 25.0), y = texture(skin_fine, q.xz * 25.0), z = texture(skin_fine, q.xy * 25.0);
		grain = all_round(skin_grain, q * 25.0, w);
		float much = mix(0.25, 1.75, texture_depth) * smooth_part * (1.0 - smoothstep(0.0007, 0.0014, px));
		float in_net = mix(0.75, 0.40, form.a) * (1.0 - lip * 0.7) * much, in_pores = form.a * tone.a * (1.0 - lip) * 1.1 * much;
		slope += slopes(x.rg, y.rg, z.rg, w) * in_net + slopes(x.ba, y.ba, z.ba, w) * in_pores;
		float hollow = grain.r * in_net * 0.45 + grain.g * in_pores;
		c *= tint(pow(vec3(0.74, 0.60, 0.55), vec3(hollow * 0.40)));
		rough += hollow * 0.12;
	}
	rough += 0.05 * tone.a * (1.0 - near); // far off the pores are too small to see but still scatter the shine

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
	float stubble = max(UV.y, 0.0) * mix(mix(mix(beard_cover.z, beard_cover.y, chin), beard_cover.x, upper), beard_cover.w, beside_ear) * (1.0 - smoothstep(0.1, 0.4, COLOR.b));
	// shaved hairs: a cool shade from the roots under the skin, and near by the single ends
	float ends = clamp(grain.a * stubble * mix(2.5, 9.0, smoothstep(0.00005, 0.00030, px)), 0.0, 1.0) * near;
	c = mix(c, mix(c, beard, 0.55), stubble * mix(1.25, 0.55, near));
	c = mix(c, beard, ends * 0.80);
	rough = mix(rough, 0.72, stubble * 0.6);

	// light that finds its way into a hollow has met skin on the way: it is redder, not greyer
	float dim = smoothstep(0.02, 0.72, open_);
	ALBEDO = c * tint(SHADE_WARMTH * mix(vec3(0.62, 0.40, 0.36), vec3(1.0), vec3(dim, sqrt(dim), sqrt(dim))));
	AO = mix(0.25, 1.0, open_);
	AO_LIGHT_AFFECT = 0.30;
	ROUGHNESS = clamp(rough, 0.12, 1.0);
	SPECULAR = mix(0.50, 0.42, darkness);
	glint = smoothstep(0.1, 0.85, open_) * (1.0 - 0.5 * min(1.0, grain.g * form.a));
	spread = clamp(REACH * max(round_, 12.0), 0.02, 0.5);
	soft_normal = normalize(NORMAL);
	NORMAL = bump_by(NORMAL, VERTEX, dFdx(height) + bent.x + dot(slope, dFdx(p)), dFdy(height) + bent.y + dot(slope, dFdy(p)));
	}
	AO *= open_air((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

// The edge between light and shade on skin: light is spread as far as it travels inside, which is much on a nostril and little on a
// forehead. Red goes furthest. Lit skin keeps its brightness; only the edge is softened.
vec3 edge_of_light(vec3 nl, vec3 width) {
	vec3 bent = nl + width;
	return mix(bent * bent / (4.0 * width), nl, step(width, nl)) * step(vec3(0.0), bent);
}

void light() {
	float nl = dot(NORMAL, LIGHT), smooth_nl = dot(soft_normal, LIGHT);
	vec3 soft = edge_of_light(mix(vec3(nl), vec3(smooth_nl), vec3(0.75, 0.35, 0.20)), spread);
	// where the skin turns away from the light the shadow map only sees the skin's own steps; there the angle alone decides
	float lit_part = ATTENUATION;
	// the soft shadow of the sun is a pattern of dots on alternate pixels; four neighbours together are even
	if (LIGHT_IS_DIRECTIONAL) {
		vec2 half_ = 0.5 - step(0.5, fract(FRAGCOORD.xy * 0.5));
		lit_part = clamp(lit_part + half_.x * dFdx(ATTENUATION) + half_.y * dFdy(ATTENUATION), 0.0, 1.0);
	}
	float shade = mix(glint, lit_part, smoothstep(-0.06, 0.12, smooth_nl));
	vec3 cast = vec3(mix(shade, sqrt(shade), 0.18), shade, shade);
	cast = mix(cast, vec3(1.0), vec3(0.090, 0.034, 0.018)); // lit skin beside a shadow lends it some of its light, mostly red
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 4.0) * thin * 0.18;
	soft *= cast * mix(0.20, 1.0, glint);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (soft * mix(vec3(1.0), 1.0 / tint(SHADE_WARMTH), smoothstep(0.0, 0.5, soft)) + vec3(0.9, 0.22, 0.12) * through * ATTENUATION);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// two shines: the dry skin itself, broad, and the thin film of oil on it, sharper
	float lit = clamp(nl, 0.0, 1.0), sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float a = ROUGHNESS * ROUGHNESS * (i == 0 ? 1.25 : 0.50), a2 = a * a;
		float d = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0)), g = 0.25 / mix(max(lit * nv, 0.05), 1.0, a);
		sum += (i == 0 ? 0.78 : 0.22) * d * g;
	}
	float f = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * min(sum * f, 4.0) * SPECULAR_AMOUNT * glint;
}
