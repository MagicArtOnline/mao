// Turns the finished solid world grey, in a wave that runs outward from the thing that is read. One pass over the screen, before anything
// see-through is drawn; the thing itself is put back by read_surface.gdshader. Not drawn, and so free, when nothing is read.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "dead.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 center;             // of the thing, in the world
uniform float skirt = 0.3;       // metres from its middle to its side: the wave starts there
uniform float reach = 0.0;       // metres the wave has run
uniform float far = 95.0;        // what lies further away counts as this far
uniform float even = 0.0;        // 1: no wave, all at once
uniform float amount = 0.0;
uniform float undo = 1.0;         // grey_world.gd: _undo()

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	vec3 picture = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, max(depth, 0.000001));
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 p = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz - center;
	float d = clamp(length(p) - skirt, 0.0, far);
	// not a perfect ball: it runs a little ahead here and stays behind there
	d *= 1.0 + 0.07 * (sin(p.x * 1.7 + p.y * 2.3) + sin(p.z * 1.9 - p.x * 0.8 + p.y));
	float wide = 0.35 + reach * 0.45;
	float gone = mix(1.0 - smoothstep(reach * 1.62 - wide, reach * 1.62, d), amount, even) * step(0.0001, amount);
	// what has just gone out shows a last breath of light at the front of the wave
	float front = gone * (1.0 - gone) * 4.0 * (1.0 - even) * (1.0 - amount);
	ALBEDO = mix(picture, dead(picture) * (1.0 + 0.22 * front), gone) * undo;
}
