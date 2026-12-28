extends StyleBox
## One crafted surface: a filled plate with a soft shadow, a fine grain, a hairline border and optional corner ticks (the
## recurring ornament, like a surveyor's plate). Used by every panel, button, field, slot and card, so they share one material.
const GRAIN_TILE := 160
static var _grain := {}

var fill := Color.BLACK
var border := Color.WHITE
var line_width := 1.0
var radius := 4
var grain := 0.0
var grain_size := 1
var ticks := Color(0, 0, 0, 0)
var shadow := 0
## A darker lower edge, for things that can be pressed.
var lip := 0.0
## A coloured strip down the left edge.
var spine := Color(0, 0, 0, 0)
var _flat := StyleBoxFlat.new()

func _draw(item: RID, rect: Rect2) -> void:
	_flat.bg_color = fill
	_flat.border_color = border
	_flat.set_border_width_all(0)
	_flat.set_corner_radius_all(radius)
	_flat.anti_aliasing = radius > 0
	_flat.shadow_color = Color(0, 0, 0, 0.34 if shadow > 0 else 0.0)
	_flat.shadow_size = shadow
	_flat.shadow_offset = Vector2(0, shadow * 0.35)
	_flat.draw(item, rect)
	if grain > 0.0 and fill.a > 0.0:
		var inside := rect.grow(-maxf(radius * 0.3, 1.0))
		RenderingServer.canvas_item_add_texture_rect(item, inside, grain_texture(grain_size).get_rid(), true, Color(1, 1, 1, grain))
	if lip > 0.0:
		RenderingServer.canvas_item_add_rect(item, Rect2(rect.position + Vector2(radius * 0.5, rect.size.y - 3), Vector2(rect.size.x - radius, 2)), Color(0, 0, 0, lip))
	if spine.a > 0.0:
		RenderingServer.canvas_item_add_rect(item, Rect2(rect.position + Vector2(2, 3), Vector2(4, rect.size.y - 6)), spine)
	if border.a > 0.0 and line_width > 0.0:
		_flat.bg_color = Color(border, 0.0)
		_flat.shadow_size = 0
		_flat.set_border_width_all(ceili(line_width))
		_flat.draw(item, rect)
	if ticks.a > 0.0:
		_draw_ticks(item, rect.grow(-5.0))

## Four small corner brackets just inside the border.
func _draw_ticks(item: RID, r: Rect2) -> void:
	var arm := 7.0
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = r.position + r.size * corner
		var inward: Vector2 = Vector2.ONE - corner * 2.0
		RenderingServer.canvas_item_add_line(item, at, at + Vector2(arm * inward.x, 0), ticks, line_width)
		RenderingServer.canvas_item_add_line(item, at, at + Vector2(0, arm * inward.y), ticks, line_width)

## A small seamless tile of specks and short fibres, made once in code from a fixed seed.
static func grain_texture(pixel: int) -> ImageTexture:
	if _grain.has(pixel): return _grain[pixel]
	var side := GRAIN_TILE / maxi(pixel, 1)
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in side:
		for x in side:
			var v := rng.randf()
			image.set_pixel(x, y, Color(1, 1, 1, 0.055 * v) if rng.randf() < 0.5 else Color(0, 0, 0, 0.11 * v))
	for i in side / 3:
		var at := Vector2(rng.randf() * side, rng.randf() * side)
		var step := Vector2.from_angle(rng.randf_range(-0.6, 0.6))
		var tint := Color(1, 1, 1, 0.07) if i % 2 == 0 else Color(0, 0, 0, 0.10)
		for n in rng.randi_range(5, 16):
			image.set_pixel(posmod(int(at.x), side), posmod(int(at.y), side), tint)
			at += step
	if pixel > 1: image.resize(side * pixel, side * pixel, Image.INTERPOLATE_NEAREST)
	_grain[pixel] = ImageTexture.create_from_image(image)
	return _grain[pixel]
