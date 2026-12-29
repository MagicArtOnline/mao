shader_type spatial;
render_mode cull_back;
#include "common.gdshaderinc"
// Skin. CUSTOM0 = place on the average body (m) and open sky; COLOR = lips, nails, ears, arm; UV = scalp field (m), beard field.
// Every painted detail is placed by CUSTOM0.xyz, so it follows all body shapes and movement.
uniform vec3 skin : source_color = vec3(0.76, 0.55, 0.42);
uniform vec3 blood : source_color = vec3(0.72, 0.30, 0.26);
uniform vec3 lips : source_color = vec3(0.62, 0.36, 0.32);
uniform vec3 palm : source_color = vec3(0.80, 0.60, 0.50);
uniform vec3 hair : source_color = vec3(0.12, 0.08, 0.06);
uniform float flush = 0.4;
uniform float freckles = 0.0;
uniform float shine = 0.4;
uniform float lines = 0.3;
uniform float darkness = 0.3;
uniform float brow_thickness = 1.0;
uniform float scalp_cover = 0.0; // 1: hair colour on the scalp under the hair, 0: bare
uniform float beard_cover = 0.0;
uniform vec3 muscle = vec3(0.0); // how clearly muscles show on torso, arms, legs
uniform bool first_person = false; // hides the head
// marks: up to 8 pictures wrapped round a limb. Placed by model/MarkPlacer.cs.
uniform sampler2DArray designs : filter_linear_mipmap, repeat_disable;
uniform int mark_count = 0;
uniform mat4 mark_frame[8];
uniform vec4 mark_shape[8]; // radius of the limb (below 0: not on an arm), size, turn, kind (0 ink, 1 scar)
uniform vec4 mark_ink[8]; // colour, strength
varying vec3 home;
varying float sky;
varying float thin; // ears let light through

void vertex() {
	home = CUSTOM0.xyz;
	sky = CUSTOM0.w;
	thin = COLOR.b;
}

float spot(vec3 p, vec3 c, vec3 r) {
	vec3 d = (vec3(abs(p.x), p.y, p.z) - c) / r;
	return exp(-dot(d, d));
}

float brow(vec3 p, out float grain) {
	float x = abs(p.x);
	float t = clamp((x - 0.011) / 0.044, 0.0, 1.0);
	float mid = 0.7535 + 0.0085 * sin(t * 2.5) - 0.004 * t;
	float half_width = mix(0.0050, 0.0014, pow(t, 1.4)) * brow_thickness;
	float across = (p.y - mid) / half_width;
	float lean = mix(0.9, 0.12, smoothstep(0.0, 0.45, t));
	vec2 hairs = vec2((x - (p.y - mid) * lean * 1.6) * 1150.0, (p.y - mid) * 210.0 + x * 90.0);
	grain = noise3(vec3(hairs, 3.0));
	float edge = 1.0 - smoothstep(0.30, 1.35, abs(across) + (grain - 0.5) * 0.55);
	float ends = smoothstep(0.0085, 0.0165, x + (grain - 0.5) * 0.006) * (1.0 - smoothstep(0.050, 0.0575, x + (grain - 0.5) * 0.006));
	return edge * ends * smoothstep(0.075, 0.1, p.z);
}

float line(float d, float w) { return exp(-(d * d) / (w * w)); }
float between(float a, float b, float soft, float v) { return smoothstep(a - soft, a + soft, v) * (1.0 - smoothstep(b - soft, b + soft, v)); }

// Relief of the muscles in metres: above 0 a swelling, below 0 the furrow between two. Written on the average body, like all
// skin detail; the shape of the body itself carries the size, this carries the drawing.
float relief(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	const vec3 shoulder = vec3(0.168, 0.525, 0.015), elbow = vec3(0.313, 0.349, 0.013), wrist = vec3(0.431, 0.245, 0.176);
	float h = 0.0;
	float beside = q.x - (0.150 + 0.44 * max(0.0, 0.48 - q.y));
	if (muscle.y > 0.0 && beside > -0.03 && q.y > 0.1) {
		vec3 upper = normalize(elbow - shoulder), fore = normalize(wrist - elbow);
		bool low = dot(q - elbow, fore) > 0.0;
		vec3 way = low ? fore : upper, from = low ? elbow : shoulder;
		float t = dot(q - from, way) / (low ? 0.228 : 0.228);
		vec3 side = q - from - way * dot(q - from, way);
		vec3 front = normalize(vec3(0.0, 0.0, 1.0) - way * way.z), outer = cross(front, way);
		if (outer.x < 0.0) outer = -outer;
		float f = dot(side, front), o = dot(side, outer), turn = atan(o, f), a = 0.0; // 0 front, +1.57 outside, 3.14 back
		if (!low) {
			// the shoulder cap ends in a point on the outside; below it biceps in front and triceps behind
			float cap = 0.60 - 0.30 * abs(turn - 1.45);
			a -= line(t - cap, 0.055) * smoothstep(0.012, 0.03, o + 0.02) * 0.0022 * smoothstep(0.0, 0.25, t);
			a += between(0.42, 0.86, 0.12, t) * line(turn - 0.1, 0.75) * 0.0024;
			a -= between(0.50, 0.95, 0.08, t) * (line(turn - 1.30, 0.20) + line(turn + 1.25, 0.20)) * 0.0024;
			a += between(0.28, 0.66, 0.10, t) * (line(abs(turn) - 2.45, 0.42)) * 0.0020;
			a -= between(0.62, 0.92, 0.08, t) * line(abs(turn) - 3.14, 0.35) * 0.0016;
		} else {
			a += between(0.02, 0.42, 0.10, t) * line(turn - 0.9, 0.5) * 0.0020;
			a -= between(0.05, 0.62, 0.10, t) * (line(turn - 0.25, 0.16) + line(turn - 1.75, 0.16) * 0.8) * 0.0016;
			a -= between(0.05, 0.60, 0.10, t) * line(abs(turn) - 2.7, 0.18) * 0.0012;
		}
		a *= low ? smoothstep(0.0, 0.10, t) : 1.0 - smoothstep(0.90, 0.99, t);
		a *= smoothstep(0.035, 0.080, distance(q, elbow));
		h += a * muscle.y * smoothstep(-0.03, 0.01, beside);
	}
	if (muscle.x > 0.0 && q.y > 0.08) {
		float t = 0.0, on = 1.0 - smoothstep(-0.01, 0.03, beside);
		if (q.z > 0.03) {
			float outline = 0.062 + 0.10 * max(0.0, q.y - 0.17); // outer edge of the straight belly muscle
			float belly = between(0.10, 0.36, 0.03, q.y);
			t -= belly * line(q.x, 0.007) * 0.0026;
			t -= belly * line(q.x - outline, 0.010) * 0.0030;
			float inside = 1.0 - smoothstep(outline - 0.015, outline, q.x);
			for (int i = 0; i < 3; i++) t -= inside * line(q.y - (0.190 + 0.045 * float(i)) - 0.12 * q.x, 0.0065) * 0.0026;
			// slanting side muscles and the line down to the hip
			t -= between(0.17, 0.33, 0.02, q.y) * smoothstep(outline + 0.01, outline + 0.03, q.x) * line(mod(q.y + 0.9 * q.x, 0.042) - 0.021, 0.008) * 0.0014;
			t -= line(q.y - (0.105 + 0.75 * (q.x - 0.055)), 0.010) * smoothstep(0.05, 0.07, q.x) * 0.0028;
			// breastbone, collar bones, and the line between chest and shoulder
			t -= between(0.36, 0.485, 0.02, q.y) * line(q.x, 0.010) * 0.0030;
			t += line(q.y - 0.508 - 0.06 * q.x, 0.007) * between(0.03, 0.14, 0.015, q.x) * 0.0026;
			t -= line(q.x - 0.135 - 0.35 * (0.47 - q.y), 0.010) * between(0.40, 0.49, 0.02, q.y) * 0.0034;
		} else {
			t -= between(0.10, 0.50, 0.04, q.y) * line(q.x, 0.011) * 0.0045;
			t += between(0.08, 0.34, 0.05, q.y) * line(q.x - 0.034, 0.016) * 0.0030;
			t -= between(0.36, 0.52, 0.03, q.y) * line(q.x - 0.075 - 0.5 * abs(q.y - 0.44), 0.012) * 0.0030;
		}
		h += t * muscle.x * on;
	}
	if (muscle.z > 0.0 && q.y < 0.05) {
		bool low = q.y < -0.369;
		float along = low ? (-0.369 - q.y) / 0.376 : (0.049 - q.y) / 0.418;
		vec2 axis = low ? mix(vec2(0.158, 0.014), vec2(0.210, -0.002), along) : mix(vec2(0.108, 0.028), vec2(0.158, 0.020), along);
		float turn = atan(q.x - axis.x, q.z - axis.y), back = abs(turn) > 1.571 ? 1.0 : 0.0, g = 0.0; // 0 front, + outside, 3.14 back
		if (!low) {
			float spread = 0.62 - 0.35 * along;
			g += between(0.25, 0.75, 0.15, along) * line(turn, 0.38) * 0.0022;
			g -= between(0.35, 0.86, 0.08, along) * (line(turn - spread, 0.13) + line(turn + spread, 0.13)) * 0.0030;
			g += line(along - 0.84, 0.075) * line(turn + 0.85, 0.42) * 0.0050; // the drop shape inside above the knee
			g += line(along - 0.76, 0.10) * line(turn - 0.85, 0.40) * 0.0034;
			g -= between(0.20, 0.90, 0.08, along) * line(turn - 1.55, 0.15) * 0.0026;
			g -= between(0.10, 0.55, 0.10, along) * line(turn + 1.10 + 0.5 * along, 0.14) * 0.0022;
			g -= between(0.45, 0.95, 0.10, along) * line(abs(turn) - 3.14, 0.20) * 0.0030;
			g -= line(along - 0.94, 0.030) * line(turn, 0.55) * 0.0024;
		} else {
			float end = 0.50 - 0.06 * step(0.0, turn) + 0.10 * abs(abs(turn) - 2.5);
			g -= between(0.10, 0.44, 0.06, along) * line(abs(turn) - 3.14, 0.17) * 0.0036;
			g -= line(along - end, 0.035) * back * smoothstep(1.57, 1.9, abs(turn)) * 0.0032;
			g += between(0.10, 0.42, 0.08, along) * line(abs(turn) - 2.45, 0.40) * 0.0030;
			g -= between(0.10, 0.62, 0.08, along) * line(turn - 1.25, 0.16) * 0.0022;
			g -= between(0.12, 0.70, 0.08, along) * line(turn + 0.95, 0.16) * 0.0024;
		}
		g *= low ? smoothstep(0.0, 0.08, along) : 1.0 - smoothstep(0.92, 0.99, along);
		h += g * muscle.z;
	}
	return h;
}

void fragment() {
	vec3 p = home;
	if (first_person && p.y > 0.60 && abs(p.x) < 0.11) discard;
	float px = max(length(dFdx(p)), length(dFdy(p)));
	bool head = p.y > 0.60 && abs(p.x) < 0.10;
	float cloud = noise3(p * 38.0) * 0.6 + noise3(p * 95.0) * 0.4;
	vec3 c = skin * mix(0.93, 1.06, cloud);
	float height = 0.0;

	// blood near the surface: cheeks, nose, ears, chin, knuckles, elbows, knees
	float warm = COLOR.b * 0.75;
	if (head) {
		warm += spot(p, vec3(0.038, 0.703, 0.135), vec3(0.018, 0.015, 0.03)) * 0.75;
		warm += spot(p, vec3(0.0, 0.699, 0.165), vec3(0.013, 0.012, 0.02)) * 0.7;
		warm += spot(p, vec3(0.0, 0.632, 0.145), vec3(0.014, 0.010, 0.02)) * 0.3;
		warm += spot(p, vec3(0.031, 0.7285, 0.150), vec3(0.018, 0.008, 0.02)) * 0.35;
	}
	warm += smoothstep(0.42, 0.47, abs(p.x)) * (0.25 + 0.3 * noise3(p * 90.0));
	c = mix(c, blood, clamp(warm * flush * mix(0.55, 0.3, darkness), 0.0, 0.6));
	// the eye sockets are a little deeper in colour, palms and soles lighter on dark skin
	if (head) c *= 1.0 - 0.16 * spot(p, vec3(0.031, 0.733, 0.145), vec3(0.021, 0.013, 0.03));

	float cells = 0.0;
	if (freckles > 0.0) {
		float where = head ? smoothstep(0.66, 0.70, p.y) * smoothstep(0.775, 0.735, p.y) * smoothstep(0.08, 0.11, p.z) : 0.35 * smoothstep(0.40, 0.5, noise3(p * 14.0));
		for (int layer = 0; layer < 2; layer++) {
			vec3 q = p * (layer == 0 ? 330.0 : 560.0) + float(layer) * 7.7;
			vec3 cell = floor(q);
			float on = step(1.0 - 0.36 * freckles, hash13(cell + 3.0));
			vec3 centre = vec3(hash13(cell), hash13(cell + 11.0), hash13(cell + 23.0)) * 0.5 + 0.25;
			cells = max(cells, on * (1.0 - smoothstep(0.16, 0.36, length(fract(q) - centre))) * where);
		}
		cells *= 1.0 - smoothstep(0.0012, 0.004, px) * 0.6;
		c = mix(c, c * mix(vec3(0.60, 0.42, 0.30), vec3(0.62, 0.55, 0.5), darkness), cells * 0.75);
	}
	// lines: forehead, beside the eyes, nose to mouth. Shallow, only in the normal and a little darker
	if (head && lines > 0.0) {
		float crease = 0.0;
		float brow_band = smoothstep(0.764, 0.770, p.y) * smoothstep(0.796, 0.786, p.y) * smoothstep(0.045, 0.02, abs(p.x)) * smoothstep(0.09, 0.12, p.z);
		crease += brow_band * pow(0.5 + 0.5 * sin((p.y + 0.0015 * sin(p.x * 160.0)) * 820.0), 6.0) * 0.7;
		vec2 corner = vec2(abs(p.x) - 0.0475, p.y - 0.727);
		float angle = atan(corner.y, corner.x), reach = length(corner);
		crease += smoothstep(0.019, 0.007, reach) * smoothstep(0.002, 0.006, reach) * smoothstep(1.0, 0.5, abs(angle)) * pow(0.5 + 0.5 * cos(angle * 11.0), 5.0);
		float fold_x = 0.0175 + (0.7000 - p.y) * 0.36;
		crease += smoothstep(0.0028, 0.0, abs(abs(p.x) - fold_x)) * smoothstep(0.664, 0.676, p.y) * smoothstep(0.7025, 0.695, p.y) * smoothstep(0.11, 0.125, p.z) * 0.8;
		crease *= lines * (1.0 - smoothstep(0.0008, 0.0025, px));
		height -= crease * 0.0006;
		c *= 1.0 - 0.20 * crease;
	}

	if (muscle != vec3(0.0) && !head) {
		float m = relief(p);
		height += m;
		c *= 1.0 + clamp(m * 32.0, -0.16, 0.05); // furrows get less light than a normal alone can show
	}

	float rough = mix(0.62, 0.36, shine) + (cloud - 0.5) * 0.12;
	float lip = smoothstep(0.35, 0.75, COLOR.r);
	if (lip > 0.0) {
		float fine = noise3(vec3(p.x * 1100.0, p.y * 90.0, 1.0));
		c = mix(c, lips * mix(0.86, 1.06, fine), lip * 0.85);
		c *= 1.0 - 0.45 * lip * smoothstep(0.0016, 0.0002, abs(p.y - 0.6605 - 0.0006 * cos(p.x * 260.0)));
		rough = mix(rough, 0.40, lip);
		height += lip * (fine - 0.5) * 0.00010;
	}
	float nail = smoothstep(0.45, 0.6, COLOR.g);
	c = mix(c, mix(c, palm, 0.7) * 1.06, nail);
	rough = mix(rough, 0.28, nail);

	// pores and small folds, only near
	float near = 1.0 - smoothstep(0.0003, 0.0011, px);
	height += near * (noise3(p * 900.0) - 0.5) * 0.00006;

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

	// hair that is only painted: scalp under the hair, stubble, brows
	float root = smoothstep(-0.002, 0.010, UV.x + (noise3(p * 420.0) - 0.5) * 0.008);
	float dots = noise3(p * vec3(1500.0, 700.0, 1500.0));
	// under hair the scalp lies in shade and does not shine, so gaps between locks read as depth
	c = mix(c, hair * mix(0.35, 0.75, dots), root * scalp_cover * (0.75 + 0.25 * dots));
	rough = mix(rough, 1.0, root * scalp_cover);
	float stubble = UV.y * beard_cover;
	c = mix(c, mix(c, hair, 0.75), stubble * mix(0.45, smoothstep(0.38, 0.75, dots), near) * 0.75);
	if (head) {
		float grain;
		float b = brow(p, grain);
		c = mix(c, mix(hair, c, 0.12) * mix(0.8, 1.25, grain), b * 0.86);
		rough = mix(rough, 0.6, b);
		height += b * grain * 0.00025;
	}

	ALBEDO = c * mix(0.62, 1.0, smoothstep(0.05, 0.62, sky));
	AO = mix(0.35, 1.0, sky);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = rough;
	SPECULAR = 0.42;
	NORMAL = bump(NORMAL, VERTEX, height);
}

// Soft shading: light reaches past the edge of shadow and turns red there, as in real skin, at the cost of a few operations.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = mix(0.17, 0.11, darkness);
	vec3 width = vec3(wrap, wrap * 0.62, wrap * 0.52);
	vec3 soft = clamp((vec3(nl) + width) / ((1.0 + width) * (1.0 + width)), 0.0, 1.0);
	vec3 shade = mix(vec3(ATTENUATION), pow(vec3(ATTENUATION), vec3(0.85, 1.0, 1.04)), 0.6);
	float through = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 4.0) * thin * 0.28;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (soft * shade + vec3(0.9, 0.22, 0.12) * through * ATTENUATION);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float a = ROUGHNESS * ROUGHNESS, a2 = a * a;
	float d = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
	float f = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	float lit = clamp(nl, 0.0, 1.0);
	float g = 0.25 / mix(max(lit * nv, 0.05), 1.0, a);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lit * min(d * f * g, 4.0) * SPECULAR_AMOUNT;
}
