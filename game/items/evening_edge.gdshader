// The last light of the sky on the upper edges of small things, so that a dark thing stands clear of dark ground. Not a line round it:
// it follows the shape, is strongest where a surface turns away and up, and is there only in the evening.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
#include "res://look/reading/dead.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.86, 0.84, 0.92);
uniform vec3 blue : source_color = vec3(0.60, 0.68, 0.86);
uniform float evening = 0.0;
// What lies flat has no edges to show from above: such a thing (slate) gets more light on its upper side, and the blue of the sky with it.
instance uniform float lies_flat = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.6 + 0.4, 0.0, 1.0);
	ALBEDO = drained(mix(tint, blue, lies_flat) * ((0.045 + 0.05 * lies_flat) * smoothstep(0.3, 1.0, up) + 0.34 * rim) * up * evening * (1.0 - 0.45 * lies_flat), 0.0);
}
