// The light of the open sky inside the editable site (sky_light.gd), read by world position. Outside the site it is 1.
// It takes away ambient light (sky_ambient, for AO) and the sky fill (sky_share, for light()), and nothing else: sun, fire, hot
// stones and spells light a cave as they are.
uniform sampler3D sky_cells : repeat_disable, filter_linear; // x, z, y; r = light * air, g = air
uniform vec3 sky_corner = vec3(0.0);                         // world position of the texture's low corner
const float SKY_FINE = 2.0;    // texels per metre
const float SKY_CURVE = 0.7;   // eyes get used to the dark: a little sky counts for more than its share
const float SKY_LEAST = 0.12;  // what is left where no sky reaches, so that a dark place still has a shape

// 0 closed in .. 1 open sky. Smooth (quadratic, from eight filtered reads), so neither cells nor texels show.
// Ask a little in front of a surface: at + normal * 0.4 keeps the far side of a thin wall out.
float sky_at(vec3 at) {
	vec3 size = vec3(textureSize(sky_cells, 0).xzy);
	vec3 t = (at - sky_corner) * SKY_FINE;
	vec3 rim = min(t, size - t);
	if (min(min(rim.x, rim.y), rim.z) <= 0.0) return 1.0;
	vec3 i = floor(t);
	vec3 f = t - i - 0.5;
	vec3 half_mid = (0.75 - f * f) * 0.5;
	vec3 low = 0.5 * (0.5 - f) * (0.5 - f) + half_mid;
	vec3 high = 1.0 - low;
	vec3 a = (i - 0.5 + half_mid / low) / size;
	vec3 b = (i + 1.5 - half_mid / high) / size;
	vec2 sum = vec2(0.0);
	for (int k = 0; k < 8; k++) {
		bvec3 up = bvec3((k & 1) != 0, (k & 2) != 0, (k & 4) != 0);
		vec3 w = mix(low, high, vec3(up));
		sum += textureLod(sky_cells, mix(a, b, vec3(up)).xzy, 0.0).rg * w.x * w.y * w.z;
	}
	float light = sum.g > 0.004 ? pow(clamp(sum.r / sum.g, 0.0, 1.0), SKY_CURVE) : 0.0;
	return mix(1.0, light, clamp(min(rim.x, rim.z) / SKY_FINE, 0.0, 1.0));
}

// For AO: what is left of the ambient light.
float sky_ambient(float sky) {
	return mix(SKY_LEAST, 1.0, sky);
}

// The part of a light that arrives, for light(). The sky fill of daylight.gd is a directional light without a highlight, which is
// how it is told from the sun; it casts no shadow, so the earth has to hold it off here.
float sky_share(bool directional, float specular_amount, float sky) {
	return directional && specular_amount == 0.0 ? sky : 1.0;
}
