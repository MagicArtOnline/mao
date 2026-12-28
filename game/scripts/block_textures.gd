extends RefCounted
## PLACEHOLDER LOOK. Procedural pixel-art block textures, generated in code: no file, no download, no one else's art.
## One 16x16-pixel tile per material in a single atlas image (one texture, one material for all blocks), sampled with
## nearest-neighbour filtering. Presentation only: nothing here is a terrain or art-direction decision.
const TILE := 16
const COLUMNS := 8
const ROWS := 4
const GRASS_TOP := 0
const GRASS_SIDE := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const GRAVEL := 5
const PLANK := 6
const SLATE_DARK := 7
const AMBER := 8
const SLATE := 9
const WATER := 10
const LEAVES := 11
const LOG_SIDE := 12
const LOG_TOP := 13
const FLOWER_RED := 14
const FLOWER_YELLOW := 15
const CLOUD := 16
const SUN := 17
const EMBER := 18
const PLANK_DARK := 19
## The glowing variants live in a second image of the same layout (the emission map): only the tiles of the stones that
## can be heated are lit there, everything else is black.
static var _atlas: ImageTexture
static var _glow: ImageTexture
static var _material: StandardMaterial3D

static func _h(tile: int, x: int, y: int, salt: int = 0) -> float:
	var n: int = (x * 73856093) ^ (y * 19349663) ^ (tile * 83492791) ^ (salt * 2654435761)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0

static func _shade(base: Color, amount: float, steps: int = 4) -> Color:
	var q: float = floorf(amount * steps) / steps
	var f: float = 1.0 + (q - 0.5) * 0.5
	return Color(clampf(base.r * f, 0, 1), clampf(base.g * f, 0, 1), clampf(base.b * f, 0, 1), base.a)

static func uv_rect(tile: int) -> Rect2:
	var cell := Vector2(1.0 / COLUMNS, 1.0 / ROWS)
	var inset := Vector2(0.4 / (COLUMNS * TILE), 0.4 / (ROWS * TILE))
	return Rect2(Vector2(tile % COLUMNS, tile / COLUMNS) * cell + inset, cell - inset * 2.0)

static func atlas() -> ImageTexture:
	if _atlas == null: _build()
	return _atlas

static func glow() -> ImageTexture:
	if _glow == null: _build()
	return _glow

## The one material every block mesh uses: the atlas, nearest filtering, baked vertex colour for face shading and AO.
static func block_material() -> StandardMaterial3D:
	if _material == null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = atlas()
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_material = m
	return _material

## Cut-out material for flowers and other cross quads (alpha scissor, both sides).
static func plant_material() -> StandardMaterial3D:
	var m := block_material().duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func water_material() -> StandardMaterial3D:
	var m := block_material().duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.78)
	return m

static func _build() -> void:
	var img := Image.create(COLUMNS * TILE, ROWS * TILE, false, Image.FORMAT_RGBA8)
	var lit := Image.create(COLUMNS * TILE, ROWS * TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0))
	lit.fill(Color(0, 0, 0, 1))
	for tile in range(20):
		var ox: int = (tile % COLUMNS) * TILE
		var oy: int = (tile / COLUMNS) * TILE
		for y in TILE:
			for x in TILE:
				img.set_pixel(ox + x, oy + y, _pixel(tile, x, y))
	for tile in [AMBER, SLATE]:
		var ox: int = (tile % COLUMNS) * TILE
		var oy: int = (tile / COLUMNS) * TILE
		for y in TILE:
			for x in TILE:
				lit.set_pixel(ox + x, oy + y, _hot_pixel(tile, x, y))
	_atlas = ImageTexture.create_from_image(img)
	_glow = ImageTexture.create_from_image(lit)

static func _hot_pixel(tile: int, x: int, y: int) -> Color:
	var n := _h(tile, x, y, 7)
	if n > 0.86: return Color("#fff2a0")
	if n > 0.6: return Color("#ff8a2a")
	if n > 0.42: return Color("#c2380f")
	return Color("#3a0d05")

static func _pixel(tile: int, x: int, y: int) -> Color:
	var n := _h(tile, x, y)
	match tile:
		GRASS_TOP:
			return _shade(Color("#5fa043"), n)
		GRASS_SIDE:
			var edge := 3 + int(_h(tile, x, 99) * 3.0)
			if y < edge: return _shade(Color("#5fa043"), n)
			return _shade(Color("#86593a"), n)
		DIRT:
			var c := _shade(Color("#86593a"), n)
			if n > 0.93: c = Color("#5b3b26")
			return c
		STONE:
			var c := _shade(Color("#8b8f93"), n, 3)
			if (x + y * 2) % 11 == 0 and n > 0.4: c = Color("#6a6e72")
			return c
		SAND:
			return _shade(Color("#dccc8e"), n, 3)
		GRAVEL:
			var blob := _h(tile, x / 2, y / 2, 3)
			var c := _shade(Color("#8a8379"), blob, 4)
			if n > 0.9: c = Color("#b0a899")
			return c
		PLANK, PLANK_DARK:
			var base := Color("#a9794a") if tile == PLANK else Color("#7a5232")
			var row := y / 4
			var c := _shade(base, _h(tile, row, x / 5, 2) * 0.6 + n * 0.3)
			if y % 4 == 3: c = _shade(base, 0.1)
			if (x == 1 or x == 14) and y % 8 == 1: c = Color("#4a3320")
			return c
		SLATE_DARK:
			var band := (y / 3) % 2
			return _shade(Color("#3b4652"), 0.35 + band * 0.25 + n * 0.3, 4)
		AMBER:
			var c := _shade(Color("#c88f4e"), n, 4)
			if (x * 3 + y * 5) % 17 == 0: c = Color("#f0c27a")
			if n > 0.95: c = Color("#8d5a28")
			return c
		SLATE:
			var band := ((y + x / 6) / 3) % 2
			var c := _shade(Color("#5f83a1"), 0.3 + band * 0.25 + n * 0.35, 4)
			if n > 0.96: c = Color("#a7c4d9")
			return c
		WATER:
			var wave := _h(tile, x / 3, y, 5)
			var c := _shade(Color("#2f6fb8"), wave * 0.7 + n * 0.2, 4)
			if wave > 0.9: c = Color("#8cc3f0")
			return c
		LEAVES:
			var c := _shade(Color("#2f7a2f"), n, 4)
			if n < 0.12: c = Color("#1c4d1d")
			return c
		LOG_SIDE:
			return _shade(Color("#6a4a2b"), _h(tile, x, 0, 1) * 0.7 + n * 0.2, 4)
		LOG_TOP:
			var dx := x - 7.5
			var dy := y - 7.5
			var ring := int(sqrt(dx * dx + dy * dy)) % 2
			return _shade(Color("#b48a58") if ring == 0 else Color("#8f6a3c"), n * 0.4 + 0.3)
		FLOWER_RED, FLOWER_YELLOW:
			var petal := Color("#d8362f") if tile == FLOWER_RED else Color("#f3d23b")
			var cx := 7.5
			if x >= 7 and x <= 8 and y >= 7: return Color("#3f8a2c")
			if y >= 11 and (x == 5 or x == 10) and y <= 12: return Color("#3f8a2c")
			var d := Vector2(x - cx, y - 4.5).length()
			if d < 3.2: return Color("#f7e66a") if d < 1.2 else petal
			return Color(0, 0, 0, 0)
		CLOUD:
			return _shade(Color("#ffffff"), 0.85 + n * 0.15, 3)
		SUN:
			return _shade(Color("#fff3b0"), 0.75 + n * 0.25, 3)
		EMBER:
			return Color("#ffb347") if n > 0.4 else Color("#ff6a1f")
	return Color(1, 0, 1, 0)
