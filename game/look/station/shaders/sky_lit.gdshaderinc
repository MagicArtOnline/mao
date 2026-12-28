// For opaque surfaces that can stand in a dug place: a shader includes this and calls sky_lit(sky, SPECULAR) in fragment().
// light() is Godot's own shading (Burley, Schlick-GGX, backlight), so under the open sky nothing changes; only the sky fill is
// weakened where little sky is seen.
#include "sky_light.gdshaderinc"
varying float lit_sky;
varying float lit_specular;

float schlick(float u) {
	float m = 1.0 - u;
	return m * m * m * m * m;
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = clamp(dot(NORMAL, VIEW), 0.0001, 1.0);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION * sky_share(LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT, lit_sky);

	float bend = 2.0 * lh * lh * ROUGHNESS - 0.5;
	float diffuse = nl * (1.0 + bend * schlick(nv)) * (1.0 + bend * schlick(nl)) / PI;
	DIFFUSE_LIGHT += arriving * (diffuse + (1.0 / PI - diffuse) * BACKLIGHT);

	float a = ROUGHNESS * ROUGHNESS;
	float k = a / (1.0 - nh * nh + nh * nh * a * a);
	float visible = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	vec3 f0 = mix(vec3(0.16 * lit_specular * lit_specular), ALBEDO, METALLIC);
	vec3 fresnel = f0 + (clamp(dot(f0, vec3(16.5)), METALLIC, 1.0) - f0) * schlick(lh);
	SPECULAR_LIGHT += arriving * SPECULAR_AMOUNT * nl * (k * k / PI) * visible * fresnel;
}
