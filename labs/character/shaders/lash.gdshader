shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "common.gdshaderinc"
// Lashes: fine tapered lines on the thin strips along the lids. UV.x = place along the lid, UV.y = 0 lid, 1 tips,
// UV2.x = 1 on the upper lid.
uniform vec3 colour : source_color = vec3(0.05, 0.035, 0.03);
uniform float reach = 0.8;
uniform bool first_person = false;

void fragment() {
	if (first_person) discard;
	float long_ = reach * mix(0.55, 1.0, UV2.x), v = UV.y / long_;
	float on = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float count = mix(26.0, 38.0, UV2.x) + float(layer) * 11.0;
		float u = (UV.x + UV.y * 0.10 * sign(UV.x - 0.42) * abs(UV.x - 0.42) * 2.0) * count;
		float id = floor(u), chance = hash13(vec3(id, float(layer), 3.0));
		float middle = 0.5 + (chance - 0.5) * 0.4 + (hash13(vec3(id, 7.0, float(layer))) - 0.5) * 0.7 * v;
		float width = 0.40 * (1.0 - clamp(v / (0.65 + 0.35 * chance), 0.0, 1.0));
		float px = fwidth(u);
		on = max(on, clamp((width - abs(fract(u) - middle)) / max(px, 0.02) + 0.5, 0.0, 1.0) * step(v, 0.65 + 0.35 * chance));
	}
	on = max(on, smoothstep(0.24, 0.12, UV.y) * mix(0.35, 1.0, UV2.x));
	ALBEDO = colour;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	ALPHA = on * 0.92;
}
