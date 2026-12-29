shader_type canvas_item;
// The standing world behind the game screen: out of focus, cooler and darker, darkest at the top and the bottom where the lettering is.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec3 ink : source_color = vec3(0.03, 0.035, 0.045);
uniform float shown : hint_range(0.0, 1.0) = 1.0;

const int RINGS = 3;
const int SPOKES = 8;

void fragment() {
	vec3 sum = textureLod(screen, SCREEN_UV, 3.0).rgb;
	for (int r = 1; r <= RINGS; r++) {
		for (int s = 0; s < SPOKES; s++) {
			float turn = (float(s) + 0.5 * float(r)) * TAU / float(SPOKES);
			sum += textureLod(screen, SCREEN_UV + vec2(cos(turn), sin(turn)) * SCREEN_PIXEL_SIZE * 11.0 * float(r) * shown, 3.0 * shown).rgb;
		}
	}
	vec3 soft = sum / float(RINGS * SPOKES + 1);
	float grey = dot(soft, vec3(0.3, 0.55, 0.15));
	soft = mix(soft, vec3(grey), 0.25 * shown);
	float edge = smoothstep(0.30, 0.0, UV.y) * 0.45 + smoothstep(0.72, 1.0, UV.y) * 0.4;
	float side = pow(abs(UV.x - 0.5) * 2.0, 2.0) * 0.25;
	COLOR = vec4(mix(soft, ink, clamp(0.42 + edge + side, 0.0, 0.95) * shown), 1.0);
}
