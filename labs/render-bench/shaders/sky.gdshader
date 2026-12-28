shader_type sky;
// No TIME here on purpose: a moving sky would re-render its reflection map every frame.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 band : source_color;
uniform vec3 cloud_lit : source_color;
uniform vec3 cloud_dark : source_color;
uniform vec3 low : source_color;
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.9, 0.75);
uniform float sun_glow = 0.6;
uniform float energy = 1.0;
uniform float stars = 0.0;
uniform float cover = 0.5;
float fbm(vec2 p) {
	return texture(noise_tex, p).r * 0.55 + texture(noise_tex, p * 2.3 + 0.2).r * 0.28 + texture(noise_tex, p * 5.1 + 0.6).r * 0.17;
}
void sky() {
	vec3 d = normalize(EYEDIR);
	float y = max(d.y, 0.0);
	vec3 c = mix(horizon, zenith, pow(smoothstep(0.0, 0.75, y), 0.62));
	vec3 s = normalize(sun_dir);
	float side = max(dot(normalize(d.xz + vec2(1e-5)), normalize(s.xz + vec2(1e-5))) * 0.5 + 0.5, 0.0);
	c = mix(c, band, exp(-y * 7.5) * pow(side, 2.2) * 0.9);
	float sd = max(dot(d, s), 0.0);
	c += sun_tint * (pow(sd, 6.0) * 0.16 + pow(sd, 48.0) * 0.38) * sun_glow;
	if (d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.13);
		vec2 q = uv * vec2(0.040, 0.066) + 0.13;
		float n = fbm(q);
		float n_sun = fbm(q + normalize(s.xz + vec2(1e-5)) * 0.022);
		float a = smoothstep(1.0 - cover, 1.0 - cover + 0.17, n) * smoothstep(0.02, 0.16, d.y);
		float lit = clamp(0.5 + (n - n_sun) * 5.5, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_lit, lit);
		cc += sun_tint * pow(sd, 8.0) * 0.35 * sun_glow;
		c = mix(c, cc, a * 0.82);
		if (stars > 0.0) {
			vec3 g = floor(d * 190.0);
			float r = fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			vec3 f = fract(d * 190.0) - 0.5;
			c += vec3(0.85, 0.92, 1.0) * smoothstep(0.9972, 1.0, r) * smoothstep(0.42, 0.05, length(f)) * stars * (1.0 - a) * smoothstep(0.12, 0.5, d.y);
		}
	}
	c = mix(c, low, smoothstep(0.0, -0.10, d.y));
	COLOR = c * energy;
}
