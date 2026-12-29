// The drawing of muscles on the skin. The body's shape carries their size; this gives the furrows between them.
uniform vec3 muscle = vec3(0.0); // how clearly muscles show on torso, arms, legs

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
