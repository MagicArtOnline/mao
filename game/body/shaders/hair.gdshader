shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one, depth_draw_always, depth_prepass_alpha;
#include "common.gdshaderinc"
#include "in_world.gdshaderinc"
#include "face.gdshaderinc"
// All hair in one draw. UV = place in the strand picture (data/textures/hair.png: height, chance, lean, cover).
// UV2 = metres from the root, and 1 to 2: how thin hair grows at this root (below 0 if the strip is mirrored). COLOR = chance per strip, part (0 hair, 0.5 beard, 0.75 lashes, 1 brow), place
// along the strip, open sky. CUSTOM0.w = 1 + the point of the
// face that carries a strip (0: none). A lash hangs between two: CUSTOM0 = its root on this person's resting head, UV2.x = the
// second point and how near it is to that one, COLOR.a = a third of the lid's share of a blink. TANGENT = along the strands.
uniform sampler2D strands : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool first_person = false;
uniform vec3 colour : source_color = vec3(0.2, 0.14, 0.1);
uniform vec3 roots : source_color = vec3(0.2, 0.14, 0.1);
uniform vec3 beard : source_color = vec3(0.2, 0.14, 0.1);
uniform vec3 lash : source_color = vec3(0.07, 0.05, 0.045);
uniform float root_length = 0.0;
uniform float grey = 0.0;
uniform float gloss = 0.6; // straight hair mirrors more than coily hair
varying vec3 way;
varying float open_sky;
varying float shift;
varying float flat_part; // brows and lashes hardly shine

void vertex() {
	if (CUSTOM0.w > 0.5) {
		int point = int(CUSTOM0.w - 0.5);
		vec3 rest = (head_back * vec4(VERTEX, 1.0)).xyz, moved;
		if (COLOR.g > 0.6 && COLOR.g < 0.9) {
			vec3 root = CUSTOM0.xyz, move = mix(face_move(point, COLOR.a * 3.0), face_move(int(UV2.x), COLOR.a * 3.0), fract(UV2.x));
			vec3 now = over_eye(root, root + move), centre = eye_ball[eye_at(root)].xyz;
			// it turns with the lid round the eye
			float a = atan(root.y - centre.y, root.z - centre.z) - atan(now.y - centre.y, now.z - centre.z), cs = cos(a), sn = sin(a);
			vec3 hair_ = rest - root;
			moved = now + vec3(hair_.x, hair_.y * cs - hair_.z * sn, hair_.y * sn + hair_.z * cs);
		} else moved = rest + face_move(point, 1.0);
		VERTEX += mat3(head_now) * (moved - rest);
	}
}

// Mixes as light mixes, in either renderer: a few white hairs make dark hair grey.
vec3 mix_light(vec3 a, vec3 b, float share) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(mix(pow(a, vec3(2.2)), pow(b, vec3(2.2)), share), vec3(1.0 / 2.2));
#else
	return mix(a, b, share);
#endif
}

void fragment() {
	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
	if (first_person && !IN_SHADOW_PASS) discard;
	vec4 s = texture(strands, UV);
	vec2 texels = UV * vec2(textureSize(strands, 0));
	float blur = max(0.0, 0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)))));
	bool hair_part = COLOR.g < 0.25;
	float chance = COLOR.r, along = COLOR.b;
	float strand = fract(s.g + chance * 7.13), thin = abs(UV2.y) - 1.0;
	// at the edge of the hair some strands are missing and the others begin later, so no edge is a line
	float own = fract(strand * 5.17), begins = own * max(thin * 0.45, hair_part && along > 0.0 ? 0.07 : 0.0); // a long strip has no blunt end where it comes out of others; coils have no place along (0)
	ALPHA = s.a * smoothstep(begins - 0.02, begins + 0.04, along + 0.021) * smoothstep(-0.08, 0.08, strand - thin * 0.55);
	// Sharpened here and not with ALPHA_ANTIALIASING_EDGE: that would move hair to the opaque pass, whose depth is written for
	// the whole pixel, and the sky would show through half covered strands in the middle of the head.
	ALPHA = clamp((ALPHA - 0.45) / clamp(fwidth(ALPHA), 0.02, 0.85) + 0.5, 0.0, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALPHA_SCISSOR_THRESHOLD = 0.4; // without it this renderer blends hair unsorted and adds every light on top
#endif

	vec3 c = hair_part ? mix(roots, colour, smoothstep(root_length * 0.7, root_length * 1.2 + 0.0005, UV2.x + (s.g - 0.5) * 0.012)) : COLOR.g > 0.6 && COLOR.g < 0.9 ? lash : COLOR.g > 0.9 ? beard * vec3(0.74, 0.71, 0.70) : beard;
	c *= mix(0.84, 1.18, s.g) * mix(0.94, 1.06, chance);
	c = mix(c, c * vec3(1.10, 1.04, 0.96), 0.7 * smoothstep(0.4, 1.0, along)); // tips are bleached a little by the sun
	float white = step(1.0 - grey, strand);
	white = mix(white, grey, smoothstep(0.8, 2.2, blur));
	if (COLOR.g < 0.6 || COLOR.g > 0.9) c = mix_light(c, lin(vec3(0.74, 0.73, 0.71) * mix(0.9, 1.04, s.g)), white * 0.85);
	open_sky = COLOR.g > 0.6 && COLOR.g < 0.9 ? 1.0 : COLOR.g > 0.4 && COLOR.g < 0.6 ? mix(COLOR.a, 1.0, 0.45) : COLOR.a; // short beard hairs hardly shade each other
	flat_part = COLOR.g > 0.6 ? 0.25 : 1.0;
	// between the strands of a lock it is darker, less so in light hair, which passes light on
	float pale = clamp(dot(c, vec3(0.3, 0.6, 0.1)) * 3.0, 0.0, 1.0);
	ALBEDO = c * mix(mix(0.42, 0.66, pale), 1.0, smoothstep(0.0, 0.75, s.r)) * mix(mix(0.45, 0.62, pale), 1.0, smoothstep(0.15, 0.85, open_sky));
	AO = mix(0.35, 1.0, open_sky);
	AO_LIGHT_AFFECT = 0.35;
	float lean = (s.b - 0.5) * PI * sign(UV2.y);
	vec3 t = normalize(TANGENT), n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	if (dot(n, VIEW) < 0.0) n = normalize(n - 1.2 * dot(n, VIEW) * VIEW);
	vec3 b = normalize(cross(n, t));
	way = normalize(t * cos(lean) + b * sin(lean));
	shift = (s.g - 0.5) * 0.22 + (chance - 0.5) * 0.05;
	NORMAL = normalize(n + b * (s.r - 0.5) * 0.25);
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	AO *= open_air((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

float shine_of(vec3 t, vec3 h, float power) {
	float th = dot(t, h);
	return smoothstep(-1.0, 0.0, th) * pow(max(1e-4, 1.0 - th * th), power * 0.5);
}

// Light along strands instead of on a surface: a sharp pale shine, a broad coloured one, and light that comes through.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float soft = clamp((nl + 0.30) / 1.30, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * soft * soft * 1.05;
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0) * open_sky;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * back * 0.8;
	vec3 h = normalize(LIGHT + VIEW);
	float lit = clamp(nl * 1.4 + 0.25, 0.0, 1.0) * ATTENUATION * open_sky;
	float sharp = shine_of(normalize(way + NORMAL * (shift - 0.10)), h, 90.0), broad = shine_of(normalize(way + NORMAL * (shift + 0.14)), h, 16.0);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * gloss * flat_part * (sharp * mix(vec3(0.022), sqrt(ALBEDO) * 0.06, 0.7) + broad * 0.30 * ALBEDO) * SPECULAR_AMOUNT * 2.0;
}
