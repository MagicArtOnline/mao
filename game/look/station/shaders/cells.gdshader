shader_type spatial;
// Plain cells of a terrain backend that makes its own mesh (Voxel Tools): the colours of the site by height and slope only.
#include "surface.gdshaderinc"
#include "sky_light.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wn);
	float big = texture(noise_tex, wp.xz * 0.021).r;
	float mid = texture(noise_tex, wp.xz * 0.11 + 0.37).r;
	float fine = tri_noise(wp, n, 0.75);
	float sky = sky_at(wp + n * 0.4);
	// turf only where the sky reaches: the mesh does not say what was dug
	float turf = smoothstep(0.6, 0.9, n.y) * smoothstep(0.75, 0.95, sky);
	vec3 col = mix(soil_color(big, mid, fine), turf_color(big, mid, fine), turf);
	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.25;
	AO = sky_ambient(sky);
	EMISSION = sky_less_fill(sky, ALBEDO, NORMAL, VIEW, ROUGHNESS, vec3(0.0), VIEW_MATRIX);
}
