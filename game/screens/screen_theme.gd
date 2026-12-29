extends RefCounted
## The game screen's own roles on top of the menus' theme (shell/menu_theme.gd): large quiet lettering on the veil instead of boxes.
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const MenuTheme = preload("res://shell/menu_theme.gd")
## role: [size, colour token, letter spacing]
const LETTERING := {
	"TabLabel": [22, "text_dim", 1], "HeadingLabel": [30, "text", 0], "SubheadLabel": [19, "accent", 0], "FigureLabel": [64, "text", -1],
	"ValueLabel": [20, "text", 0], "QuoteLabel": [17, "text_dim", 0]}

static func build(tokens) -> Theme:
	var theme := MenuTheme.build(tokens)
	for role in LETTERING:
		theme.set_type_variation(role, "Label")
		theme.set_font_size("font_size", role, LETTERING[role][0])
		theme.set_color("font_color", role, tokens.get(LETTERING[role][1]))
		theme.set_font("font", role, ThemeBuilder.display(LETTERING[role][2]))
	_rows(theme, tokens)
	return theme

## RowButton: an entry of a list. Bare at rest, a soft band when pointed at, a brass edge when chosen.
static func _rows(theme: Theme, tokens) -> void:
	theme.set_type_variation("RowButton", "Button")
	var band := func(fill: Color, spine: Color) -> StyleBox:
		var out := ThemeBuilder.plate(tokens, fill, Color(0, 0, 0, 0), 14, 9)
		out.grain = 0.0
		out.spine = spine
		return out
	var clear := Color(0, 0, 0, 0)
	theme.set_stylebox("normal", "RowButton", band.call(clear, clear))
	theme.set_stylebox("disabled", "RowButton", band.call(clear, clear))
	theme.set_stylebox("hover", "RowButton", band.call(Color(tokens.text, 0.06), clear))
	for state in ["pressed", "hover_pressed"]: theme.set_stylebox(state, "RowButton", band.call(Color(tokens.accent, 0.13), tokens.accent))
	var ring := ThemeBuilder.plate(tokens, clear, Color(tokens.accent, 0.9), 14, 9)
	ring.grain = 0.0
	theme.set_stylebox("focus", "RowButton", ring)
