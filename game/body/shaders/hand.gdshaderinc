// Knuckles, nails, tendons and palm lines of the hands, painted by place on the average body (tools/character/skin/hand.py).
uniform sampler2D hand : filter_linear_mipmap, repeat_disable; // relief, blood, palm, nail; fields: back, palm, back of the thumb
const float HAND_FROM = -0.05, HAND_LONG = 0.23, HAND_WIDE = 0.144, HAND_DEEP = 0.0010;
// left hand: middle, along, across, out of the back; the right one is its mirror
const vec3 HAND_AT = vec3(0.43119, 0.24518, 0.17565);
const mat3 HAND_WAY = mat3(vec3(0.30745, -0.58664, 0.74922), vec3(-0.48365, 0.58173, 0.65397), vec3(0.81949, 0.56342, 0.10488));
const vec3 THUMB_AT = vec3(0.41951, 0.23059, 0.21344);
const mat3 THUMB_WAY = mat3(vec3(-0.32775, -0.36006, 0.87346), vec3(-0.88329, -0.21126, -0.41853), vec3(-0.33522, 0.90869, 0.24880));

vec4 hand_field(vec3 way, float row, float share, float px, inout vec2 bent) {
	if (share < 0.01) return vec4(0.0);
	vec2 at = vec2((way.x - HAND_FROM) / HAND_LONG, clamp(0.5 - way.y / HAND_WIDE, 0.01, 0.99)), one = 1.0 / vec2(textureSize(hand, 0));
	float lod = max(log2(px / 0.0003), 0.0), lod_ = min(lod, 4.0);
	at.y = (at.y + row) / 3.0;
	vec2 far = one * exp2(lod_);
	vec2 rise = vec2(textureLod(hand, at + vec2(far.x, 0.0), lod_).r - textureLod(hand, at - vec2(far.x, 0.0), lod_).r,
		textureLod(hand, at + vec2(0.0, far.y), lod_).r - textureLod(hand, at - vec2(0.0, far.y), lod_).r) / (2.0 * far) * HAND_DEEP;
	bent += share * vec2(dot(rise, dFdx(at)), dot(rise, dFdy(at)));
	return textureLod(hand, at, lod_) * share;
}

// p, facing: place and direction on the average body. bent: slope of the relief per pixel across and down.
vec4 hand_paint(vec3 p, vec3 facing, float px, out vec2 bent) {
	bent = vec2(0.0);
	vec3 side = vec3(p.x < 0.0 ? -1.0 : 1.0, 1.0, 1.0), n = facing * side;
	vec3 way = (p * side - HAND_AT) * HAND_WAY, thumb = (p * side - THUMB_AT) * THUMB_WAY;
	float on = smoothstep(-0.05, -0.03, way.x);
	if (on <= 0.0 || abs(p.x) < 0.36) return vec4(0.5, 0.0, 0.0, 0.0);
	float in_thumb = smoothstep(0.026, 0.034, thumb.x) * (1.0 - smoothstep(0.013, 0.017, abs(thumb.y))) * (1.0 - smoothstep(0.016, 0.022, abs(thumb.z))) * smoothstep(-0.1, 0.35, dot(n, THUMB_WAY[2]));
	float back = smoothstep(-0.25, 0.25, dot(n, HAND_WAY[2])) * (1.0 - in_thumb);
	return hand_field(way, 0.0, back, px, bent) + hand_field(way, 1.0, 1.0 - back - in_thumb, px, bent) + hand_field(thumb, 2.0, in_thumb, px, bent);
}
