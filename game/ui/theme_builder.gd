extends RefCounted
## Builds the one Theme of the interface from the tokens (ui_tokens.gd), on either of its two surfaces: INK (plates over the
## world, the workbench desk) or PAPER (cards on the desk). Label roles are type variations: TitleLabel, CapsLabel,
## SmallLabel, DimLabel; PrimaryButton is the page's one main action and FlatButton a quiet one.
const Icons = preload("res://ui/icons.gd")
const Plate = preload("res://ui/plate_style.gd")
const DISPLAY = preload("res://ui/fonts/seshat.otf")
enum { INK, PAPER }

static func plate(tokens, fill: Color, border: Color, margin_x: float = 10.0, margin_y: float = 5.0) -> Plate:
	var p := Plate.new()
	p.fill = fill
	p.border = border
	p.line_width = tokens.line_width
	p.radius = tokens.radius
	p.grain = tokens.grain
	p.grain_size = tokens.grain_size
	p.content_margin_left = margin_x
	p.content_margin_right = margin_x
	p.content_margin_top = margin_y
	p.content_margin_bottom = margin_y
	return p

## A framed panel over the world: ink, brass hairline, corner ticks, soft shadow.
static func framed(tokens, margin: float = 18.0) -> Plate:
	var p := plate(tokens, tokens.ink, Color(tokens.line, 0.75), margin, margin * 0.8)
	p.ticks = Color(tokens.accent, 0.55)
	p.shadow = 8
	return p

static func font(embolden: float = 0.0, spacing: int = 0) -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = embolden
	f.spacing_glyph = spacing
	return f

## The lettering of titles and large numbers (ui/fonts/); what it does not have comes from the plain font.
static func display(spacing: int = 0) -> Font:
	var f := FontVariation.new()
	f.base_font = DISPLAY
	f.fallbacks = [ThemeDB.fallback_font]
	f.spacing_glyph = spacing
	return f

static func build(tokens, surface: int) -> Theme:
	var paper := surface == PAPER
	var fg: Color = tokens.paper_text if paper else tokens.text
	var dim: Color = tokens.paper_dim if paper else tokens.text_dim
	var edge: Color = tokens.paper_line if paper else Color(tokens.line, 0.7)
	var strong: Color = tokens.paper_text if paper else tokens.accent
	var field: Color = tokens.paper_raised if paper else tokens.raised
	var theme := Theme.new()
	theme.default_font = font()
	theme.default_font_size = 13 if paper else 14
	_labels(theme, fg, dim, strong)
	_buttons(theme, tokens, fg, dim, edge, strong, field, paper)
	_fields(theme, tokens, fg, edge, strong, field, paper)
	_popup(theme, tokens)
	_tabs(theme, tokens)
	_scroll(theme, tokens)
	return theme

static func _labels(theme: Theme, fg: Color, dim: Color, strong: Color) -> void:
	theme.set_color("font_color", "Label", fg)
	for role in [["TitleLabel", 22, fg, 0.5, 0], ["CapsLabel", 12, strong, 0.45, 1], ["SmallLabel", 11, dim, 0.0, 0], ["DimLabel", 13, dim, 0.0, 0], ["StrongLabel", 14, fg, 0.45, 0]]:
		theme.set_type_variation(role[0], "Label")
		theme.set_font_size("font_size", role[0], role[1])
		theme.set_color("font_color", role[0], role[2])
		theme.set_font("font", role[0], font(role[3], role[4]))

static func _button_states(theme: Theme, type: String, normal: Plate, hover: Plate, pressed: Plate, disabled: Plate) -> void:
	theme.set_stylebox("normal", type, normal)
	theme.set_stylebox("hover", type, hover)
	theme.set_stylebox("pressed", type, pressed)
	theme.set_stylebox("hover_pressed", type, pressed)
	theme.set_stylebox("disabled", type, disabled)

static func _button_colors(theme: Theme, type: String, fg: Color, over: Color, off: Color) -> void:
	for state in ["", "pressed_", "hover_", "focus_", "hover_pressed_"]:
		var c := fg if state in ["", "focus_"] else over
		theme.set_color("font_%scolor" % state, type, c)
		theme.set_color("icon_%scolor" % (state if state != "" else "normal_"), type, c)
	theme.set_color("font_disabled_color", type, off)
	theme.set_color("icon_disabled_color", type, off)

## Focus is a shape as well as a colour: a second line outside the control.
static func _focus(tokens, strong: Color) -> Plate:
	var f := plate(tokens, Color(0, 0, 0, 0), strong, 0, 0)
	f.line_width = 2.0
	f.grain = 0.0
	return f

static func _buttons(theme: Theme, tokens, fg: Color, dim: Color, edge: Color, strong: Color, field: Color, paper: bool) -> void:
	var normal := plate(tokens, field, edge)
	normal.lip = 0.16 if paper else 0.35
	var hover := plate(tokens, field.lightened(0.35 if paper else 0.09), strong)
	hover.lip = normal.lip
	var pressed := plate(tokens, field.darkened(0.12 if paper else 0.3), strong)
	var disabled := plate(tokens, Color(field, 0.35), Color(edge, 0.35))
	for type in ["Button", "OptionButton"]:
		_button_states(theme, type, normal, hover, pressed, disabled)
		_button_colors(theme, type, fg, fg if paper else tokens.paper_raised, Color(dim, 0.55))
		theme.set_stylebox("focus", type, _focus(tokens, strong))
		theme.set_constant("h_separation", type, 7)
	theme.set_icon("arrow", "OptionButton", Icons.get_icon("chevron", 16, 2.0))
	theme.set_constant("modulate_arrow", "OptionButton", 1)
	theme.set_constant("arrow_margin", "OptionButton", 6)
	# the page's main action: a brass plate with dark lettering
	theme.set_type_variation("PrimaryButton", "Button")
	var brass := plate(tokens, tokens.accent.darkened(0.08), tokens.accent.lightened(0.25), 14, 9)
	brass.lip = 0.35
	brass.shadow = 4
	var brass_hover := plate(tokens, tokens.accent.lightened(0.12), tokens.paper_raised, 14, 9)
	brass_hover.lip = brass.lip
	brass_hover.shadow = brass.shadow
	var brass_down := plate(tokens, tokens.accent.darkened(0.25), tokens.accent, 14, 9)
	_button_states(theme, "PrimaryButton", brass, brass_hover, brass_down, plate(tokens, Color(tokens.accent, 0.25), Color(tokens.accent, 0.3), 14, 9))
	_button_colors(theme, "PrimaryButton", tokens.paper_text, tokens.paper_text, Color(tokens.paper_text, 0.6))
	theme.set_font("font", "PrimaryButton", font(0.5))
	theme.set_font_size("font_size", "PrimaryButton", 17)
	theme.set_stylebox("focus", "PrimaryButton", _focus(tokens, tokens.paper_raised))
	# a quiet button: no plate until pointed at
	theme.set_type_variation("FlatButton", "Button")
	var none := plate(tokens, Color(0, 0, 0, 0), Color(0, 0, 0, 0), 5, 3)
	none.grain = 0.0
	var over := plate(tokens, Color(strong, 0.14), Color(strong, 0.6), 5, 3)
	over.grain = 0.0
	_button_states(theme, "FlatButton", none, over, over, none)
	_button_colors(theme, "FlatButton", dim if paper else fg, fg, Color(dim, 0.35))
	# toggle
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		theme.set_stylebox(state, "CheckButton", over if state.begins_with("hover") else none)
	theme.set_stylebox("focus", "CheckButton", _focus(tokens, strong))
	_button_colors(theme, "CheckButton", fg, fg, Color(dim, 0.5))
	theme.set_icon("checked", "CheckButton", Icons.get_icon("switch_on", 30, 1.5))
	theme.set_icon("unchecked", "CheckButton", Icons.get_icon("switch_off", 30, 1.5))
	theme.set_color("button_checked_color", "CheckButton", tokens.accent)
	theme.set_color("button_unchecked_color", "CheckButton", dim)

static func _fields(theme: Theme, tokens, fg: Color, edge: Color, strong: Color, field: Color, paper: bool) -> void:
	var well := plate(tokens, field.lightened(0.3) if paper else tokens.desk.darkened(0.25), edge, 8, 4)
	theme.set_stylebox("normal", "LineEdit", well)
	theme.set_stylebox("read_only", "LineEdit", well)
	theme.set_stylebox("focus", "LineEdit", _focus(tokens, strong))
	theme.set_color("font_color", "LineEdit", fg)
	theme.set_color("caret_color", "LineEdit", fg)
	theme.set_color("font_placeholder_color", "LineEdit", Color(fg, 0.55))
	theme.set_color("selection_color", "LineEdit", Color(tokens.accent, 0.45))
	theme.set_color("font_selected_color", "LineEdit", fg)
	theme.set_constant("minimum_character_width", "LineEdit", 3)
	for part in ["up", "down"]:
		for state in ["", "_hover", "_pressed", "_disabled"]:
			theme.set_icon(part + state, "SpinBox", Icons.get_icon(part, 14, 2.2, fg))
			theme.set_color(part + state + "_icon_modulate", "SpinBox", Color.WHITE)
		for state in ["_background_hovered", "_background_pressed"]:
			var spot := plate(tokens, Color(strong, 0.16), Color(0, 0, 0, 0), 0, 0)
			spot.grain = 0.0
			theme.set_stylebox(part + state, "SpinBox", spot)
	theme.set_constant("buttons_width", "SpinBox", 18)
	theme.set_constant("field_and_buttons_separation", "SpinBox", 2)

## Dropdown lists and tooltips are always ink, so they stand off a paper card.
static func _popup(theme: Theme, tokens) -> void:
	var sheet := plate(tokens, Color(tokens.desk.lightened(0.04), 1.0), tokens.line, 6, 6)
	theme.set_stylebox("panel", "PopupMenu", sheet)
	var row := plate(tokens, Color(tokens.accent, 0.2), Color(tokens.accent, 0.7), 6, 2)
	row.grain = 0.0
	theme.set_stylebox("hover", "PopupMenu", row)
	theme.set_color("font_color", "PopupMenu", tokens.text)
	theme.set_color("font_hover_color", "PopupMenu", tokens.paper_raised)
	theme.set_constant("v_separation", "PopupMenu", 8)
	theme.set_font_size("font_size", "PopupMenu", 14)
	theme.set_icon("radio_checked", "PopupMenu", Icons.get_icon("ok", 14, 2.4))
	theme.set_icon("radio_unchecked", "PopupMenu", Icons.get_icon("blank", 14, 0.0))
	theme.set_stylebox("panel", "TooltipPanel", plate(tokens, Color(tokens.desk, 0.97), tokens.line, 10, 6))
	theme.set_color("font_color", "TooltipLabel", tokens.text)
	theme.set_font_size("font_size", "TooltipLabel", 13)

static func _tabs(theme: Theme, tokens) -> void:
	var on := plate(tokens, tokens.raised, Color(tokens.line, 0.8), 14, 5)
	var off := plate(tokens, Color(tokens.raised, 0.35), Color(tokens.line, 0.25), 14, 5)
	for type in ["TabContainer", "TabBar"]:
		theme.set_stylebox("tab_selected", type, on)
		theme.set_stylebox("tab_unselected", type, off)
		theme.set_stylebox("tab_hovered", type, plate(tokens, Color(tokens.raised, 0.7), tokens.line, 14, 5))
		theme.set_stylebox("tab_focus", type, _focus(tokens, tokens.accent))
		theme.set_color("font_selected_color", type, tokens.accent)
		theme.set_color("font_unselected_color", type, tokens.text_dim)
		theme.set_color("font_hovered_color", type, tokens.text)
		theme.set_font_size("font_size", type, 13)
	theme.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	theme.set_constant("side_margin", "TabContainer", 0)
	theme.set_stylebox("panel", "TabContainer", plate(tokens, Color(0, 0, 0, 0.22), Color(tokens.line, 0.35), 8, 8))

static func _scroll(theme: Theme, tokens) -> void:
	for type in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0, 0, 0, 0.25)
		track.set_corner_radius_all(3)
		track.set_content_margin_all(3)
		theme.set_stylebox("scroll", type, track)
		theme.set_stylebox("scroll_focus", type, track)
		for row in [["grabber", 0.55], ["grabber_highlight", 0.85], ["grabber_pressed", 1.0]]:
			var grab := StyleBoxFlat.new()
			grab.bg_color = Color(tokens.line, row[1])
			grab.set_corner_radius_all(3)
			theme.set_stylebox(row[0], type, grab)
