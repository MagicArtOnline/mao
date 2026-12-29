extends "res://shell/menu_page.gd"
## Who made the game and the licences of what it is built with. The engine's notices are asked from the engine itself, so they are always
## those of the engine that runs.
const TEXT_HEIGHT := 210.0

func _init(ui_tokens) -> void:
	super(ui_tokens)
	name = "credits"
	shade()
	var parts := sheet(Text.t("menu_credits"))
	label(parts[0], Text.t("credits_game"), "BodyLabel", true)
	label(parts[0], Text.t("credits_people_head"), "CapsLabel")
	label(parts[0], Text.t("credits_people"), "BodyLabel", true)
	label(parts[0], Text.t("credits_font_head"), "CapsLabel")
	label(parts[0], Text.t("credits_font"), "BodyLabel", true)
	label(parts[0], Text.t("credits_engine_head"), "CapsLabel")
	label(parts[0], Text.t("credits_engine", [Engine.get_version_info().string]), "BodyLabel", true)
	first = _notice(parts[0], Engine.get_license_text())
	label(parts[0], Text.t("credits_parts_head"), "CapsLabel")
	label(parts[0], Text.t("credits_parts"), "BodyLabel", true)
	_notice(parts[0], _parts())
	label(parts[0], Text.t("credits_dotnet_head"), "CapsLabel")
	label(parts[0], Text.t("credits_dotnet"), "BodyLabel", true)
	label(parts[0], Text.t("credits_sound_head"), "CapsLabel")
	label(parts[0], Text.t("credits_sound"), "BodyLabel", true)
	_notice(parts[0], _recordings())
	back_button(parts[1])

## A long text in a window of its own; the keyboard can scroll it.
func _notice(parent: Control, words: String) -> TextEdit:
	var field := TextEdit.new()
	field.text = words
	field.editable = false
	field.tab_input_mode = false
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.custom_minimum_size.y = TEXT_HEIGHT
	field.add_theme_font_size_override("font_size", 13)
	field.add_theme_color_override("font_readonly_color", tokens.text_dim)
	var plate := ThemeBuilder.plate(tokens, tokens.desk.darkened(0.25), Color(tokens.line, 0.5), 10, 8)
	for state in ["normal", "read_only"]: field.add_theme_stylebox_override(state, plate)
	parent.add_child(field)
	return field

## The recordings of sound/SOURCES.json, one paragraph each.
static func _recordings() -> String:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sound/SOURCES.json")).recordings
	return "\n\n".join(rows.values().map(func(row: Dictionary) -> String: return Text.t("credits_sound_row", [row.used_for, row.title, row.author, row.licence, row.page])))

static func _parts() -> String:
	var out := PackedStringArray()
	for component in Engine.get_copyright_info():
		out.append(component.name)
		for part in component.parts:
			for holder in part.copyright: out.append("    (c) " + holder)
			out.append("    " + part.license)
	out.append("")
	var licences := Engine.get_license_info()
	for licence in licences: out.append("%s\n\n%s\n" % [licence, licences[licence]])
	return "\n".join(out)
