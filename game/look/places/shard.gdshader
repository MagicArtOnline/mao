// A splinter of a meteor: dark, glassy metal with light far inside that shows in its cracks and along its edges. COLOR.r = height.
shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 mana : source_color;
uniform vec4 deep : source_color;
uniform float glow = 1.0;
uniform float gain = 1.0;
varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX;
	facing = abs(NORMAL);
}

float three(vec3 p) {
	vec3 w = facing / (facing.x + facing.y + facing.z);
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void fragment() {
	float n = three(at * 0.26);
	float fine = three(at * 2.1);
	ALBEDO = mix(vec3(0.045, 0.048, 0.066), vec3(0.17, 0.18, 0.235), smoothstep(0.35, 0.7, fine));
	METALLIC = 0.35;
	ROUGHNESS = mix(0.22, 0.5, fine);
	// only part of it is cracked open, more towards the foot
	float open = smoothstep(0.42, 0.60, three(at * 0.17 + 0.37) + 0.16 * (0.5 - COLOR.r));
	float vein = (1.0 - smoothstep(0.0, 0.012, abs(n - 0.5))) * open;
	float halo = (1.0 - smoothstep(0.0, 0.07, abs(n - 0.5))) * open;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float rise = mix(1.0, 0.45, COLOR.r);
	vec3 light = deep.rgb * (halo * 0.55 + rim * 0.35) + mix(mana.rgb, vec3(1.0), 0.25) * vein;
	EMISSION = light * rise * glow * gain;
	// frost has climbed its foot
	float white = smoothstep(0.42, 0.16, COLOR.r + (fine - 0.5) * 0.25);
	ALBEDO = mix(ALBEDO, vec3(0.52, 0.60, 0.70), white * 0.85);
	METALLIC *= 1.0 - white;
}
