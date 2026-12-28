// The attention of someone who looks closely: the thing itself stays sharp and is lifted a little, the rest goes soft, dim and less
// colourful. One full-screen pass that is hidden, and so free, whenever nothing is inspected.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount = 0.0;
uniform int count = 0;
uniform vec2 corners[8];         // convex outline of the object, in the units of the interface
uniform vec2 view = vec2(1280.0, 720.0); // the whole screen in those units: the window may have more or fewer pixels

const int TAPS = 14;

// Distance outside the outline; negative inside.
float outside(vec2 p) {
	if (count < 3) return 1000.0;
	float turn = 0.0;
	for (int i = 0; i < count; i++) {
		vec2 a = corners[i];
		vec2 b = corners[(i + 1) % count];
		turn += a.x * b.y - a.y * b.x;
	}
	float nearest = 1e6;
	float deepest = -1e6;
	for (int i = 0; i < count; i++) {
		vec2 a = corners[i];
		vec2 e = corners[(i + 1) % count] - a;
		vec2 w = p - a;
		nearest = min(nearest, length(w - e * clamp(dot(w, e) / max(dot(e, e), 0.001), 0.0, 1.0)));
		deepest = max(deepest, (w.x * e.y - w.y * e.x) * sign(turn) / max(length(e), 0.001));
	}
	return deepest < 0.0 ? -nearest : nearest;
}

// 1 on a soft oval around the outline, so that the clear patch has no corners; nothing for a thing that fills much of the screen.
float oval(vec2 p) {
	if (count < 3) return 0.0;
	vec2 low = corners[0];
	vec2 high = corners[0];
	for (int i = 1; i < count; i++) {
		low = min(low, corners[i]);
		high = max(high, corners[i]);
	}
	vec2 half_size = max((high - low) * 0.5, vec2(1.0));
	if (half_size.y > view.y * 0.4 || half_size.x > view.x * 0.4) return 0.0;
	vec2 q = abs(p - (low + high) * 0.5) / half_size;
	return pow(pow(q.x, 2.4) + pow(q.y, 2.4), 1.0 / 2.4);
}

void fragment() {
	vec2 at = SCREEN_UV * view;
	float far = max(smoothstep(-3.0, 56.0, outside(at)), smoothstep(1.02, 1.5, oval(at))) * amount;
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 soft = sharp;
	if (far > 0.004) {
		float reach = 0.013 / SCREEN_PIXEL_SIZE.y * far; // pixels
		float lod = clamp(log2(max(reach * 0.45, 1.0)), 0.0, 3.0);
		soft = vec3(0.0);
		for (int i = 0; i < TAPS; i++) {
			float r = sqrt((float(i) + 0.5) / float(TAPS));
			float a = float(i) * 2.39996;
			soft += textureLod(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * r * reach * SCREEN_PIXEL_SIZE, lod).rgb;
		}
		soft /= float(TAPS);
	}
	float grey = dot(soft, vec3(0.2126, 0.7152, 0.0722));
	vec3 rest = mix(soft, vec3(grey), 0.35 * far) * mix(1.0, 0.60, far);
	vec3 lifted = rest * (1.0 + 0.10 * amount * (1.0 - smoothstep(0.0, 0.35, far)));
	COLOR = vec4(lifted, 1.0);
}
