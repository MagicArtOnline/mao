extends Control
## The three steps of warmth. The one that was felt is filled, named and marked with as many rings as the thing itself shows at the touched
## place (look/reading/read_surface.gdshader); when nothing was felt every step stays an empty, broken outline.
const Rules = preload("res://scripts/focus_rules.gd")
const Text = preload("res://scripts/workbench_text.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const BANDS := ["cool", "warm", "hot"]
const COLORS := {"cool": Color("#8fb4c9"), "warm": Color("#e2a45c"), "hot": Color("#f0693a")}
const HEIGHT := 44.0
const RING := Vector2(12, 12)
const GAP := 4.0
var tokens
var band := ""

static func color(felt: String, ui_tokens) -> Color:
	return COLORS.get(felt, ui_tokens.text_dim)

func _init(ui_tokens, felt: String, width: float) -> void:
	tokens = ui_tokens
	band = felt
	custom_minimum_size = Vector2(width, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func word() -> String:
	return Text.t("band_" + band) if band != "" else Text.t("inspect_not_felt")

func _draw() -> void:
	var tint := color(band, tokens)
	if band == "":
		for i in 4: draw_arc(RING, 6.0, TAU * i / 4 + 0.25, TAU * (i + 1) / 4 - 0.25, 8, tint, 1.6, true)
	else:
		for i in Rules.RINGS[band]: draw_arc(RING, 3.4 + 3.2 * i, 0, TAU, 32, tint, 1.6, true)
	draw_string(ThemeBuilder.font(0.45), Vector2(30, 18), word().capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tokens.text)
	var step := (size.x - GAP * (BANDS.size() - 1)) / BANDS.size()
	for i in BANDS.size():
		var at := Rect2(i * (step + GAP), HEIGHT - 11.0, step, 5.0)
		if BANDS[i] == band: draw_rect(at.grow_individual(0, 1.5, 0, 1.5), tint)
		elif band != "": draw_rect(at, Color(tokens.text_dim, 0.22))
		else: draw_dashed_line(Vector2(at.position.x, at.get_center().y), Vector2(at.end.x, at.get_center().y), Color(tokens.text_dim, 0.6), 1.2, 5.0)
