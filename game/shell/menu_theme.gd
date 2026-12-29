extends RefCounted
## The look of the menus: the one interface theme (ui/theme_builder.gd) and what only menus need, as type variations. EntryButton is an
## entry of the title and pause menus, TabButton picks a page of the settings.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SIZES := {"BrandLabel": 64, "BrandLineLabel": 22, "HeadLabel": 28, "BodyLabel": 15, "HintLabel": 13}
const ENTRY := "EntryButton"
const TAB := "TabButton"
const ENTRY_SIZE := 20

static func build(tokens) -> Theme:
	var theme := ThemeBuilder.build(tokens, ThemeBuilder.INK)
	theme.default_font_size = SIZES.BodyLabel
	for role in SIZES:
		theme.set_type_variation(role, "Label")
		theme.set_font_size("font_size", role, SIZES[role])
		theme.set_color("font_color", role, {"HintLabel": tokens.text_dim, "BrandLineLabel": tokens.accent}.get(role, tokens.text))
	theme.set_font("font", "BrandLabel", ThemeBuilder.font(0.35, 14))
	theme.set_font("font", "BrandLineLabel", ThemeBuilder.font(0.2, 2))
	theme.set_font("font", "HeadLabel", ThemeBuilder.font(0.4, 1))
	_entries(theme, tokens)
	_tabs(theme, tokens)
	_sliders(theme, tokens)
	return theme

## Entries stand on the picture without a plate; the one in focus gets one, with a brass strip at its left edge.
static func _entries(theme: Theme, tokens) -> void:
	theme.set_type_variation(ENTRY, "Button")
	theme.set_font_size("font_size", ENTRY, ENTRY_SIZE)
	var rest := StyleBoxEmpty.new()
	var over := ThemeBuilder.plate(tokens, Color(tokens.raised, 0.80), Color(tokens.line, 0.6), 18, 8)
	over.spine = tokens.accent
	for state in ["normal", "disabled"]: theme.set_stylebox(state, ENTRY, rest)
	for side in ["left", "right", "top", "bottom"]: rest.set("content_margin_" + side, over.get("content_margin_" + side))
	for state in ["hover", "pressed", "hover_pressed"]: theme.set_stylebox(state, ENTRY, over)
	theme.set_stylebox("focus", ENTRY, _ring(tokens, over))
	for state in ["font_color", "font_focus_color"]: theme.set_color(state, ENTRY, tokens.text)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]: theme.set_color(state, ENTRY, tokens.accent.lightened(0.2))
	theme.set_color("font_disabled_color", ENTRY, Color(tokens.text_dim, 0.6))

static func _tabs(theme: Theme, tokens) -> void:
	theme.set_type_variation(TAB, "Button")
	var on := ThemeBuilder.plate(tokens, tokens.raised, tokens.accent, 16, 7)
	var off := ThemeBuilder.plate(tokens, Color(tokens.raised, 0.35), Color(tokens.line, 0.3), 16, 7)
	theme.set_stylebox("normal", TAB, off)
	theme.set_stylebox("hover", TAB, ThemeBuilder.plate(tokens, Color(tokens.raised, 0.7), tokens.line, 16, 7))
	for state in ["pressed", "hover_pressed"]:
		theme.set_stylebox(state, TAB, on)
		theme.set_color("font_%s_color" % state, TAB, tokens.accent)

static func _sliders(theme: Theme, tokens) -> void:
	var groove := StyleBoxFlat.new()
	groove.bg_color = tokens.desk.darkened(0.3)
	groove.border_color = Color(tokens.line, 0.7)
	groove.set_border_width_all(1)
	groove.set_corner_radius_all(3)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	var filled := groove.duplicate()
	filled.bg_color = Color(tokens.accent, 0.75)
	theme.set_stylebox("slider", "HSlider", groove)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	theme.set_icon("grabber", "HSlider", _knob(tokens.paper))
	for state in ["grabber_highlight", "grabber_disabled"]: theme.set_icon(state, "HSlider", _knob(tokens.accent.lightened(0.4)))
	for kind in ["HSlider", "TextEdit"]: theme.set_stylebox("focus", kind, _ring(tokens, null))
	theme.set_stylebox("background", "ProgressBar", groove)
	theme.set_stylebox("fill", "ProgressBar", filled)

static func _ring(tokens, over: StyleBox) -> StyleBox:
	var ring := ThemeBuilder.plate(tokens, over.fill if over != null else Color(0, 0, 0, 0), tokens.accent, 18, 8)
	ring.line_width = 2.0
	ring.grain = 0.0
	if over != null: ring.spine = tokens.accent
	return ring

static func _knob(tint: Color) -> Texture2D:
	return DPITexture.create_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><circle cx='9' cy='9' r='7' fill='#%s' stroke='#15181c' stroke-width='1.5'/></svg>" % tint.to_html(false))
