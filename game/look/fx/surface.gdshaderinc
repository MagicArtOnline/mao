// Finds the surface behind a pixel, so that light can lie on whatever is really there: a round stone, a plank, the ground.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

vec3 surface_at(vec2 screen, mat4 inv_projection, mat4 inv_view) {
	float depth = texture(depth_tex, screen).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = inv_projection * vec4(vec3(screen, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 v = inv_projection * vec4(screen * 2.0 - 1.0, depth, 1.0);
#endif
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}
