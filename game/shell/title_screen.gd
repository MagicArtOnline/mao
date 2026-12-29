extends "res://shell/menu_list.gd"
## The first thing the player sees: the clearing at dusk, the name, and what to do. The picture is a still made by the game itself
## (tools/screenshot/shell_art.gd), so the title is there at once and costs nothing.
const Emblem = preload("res://shell/emblem.gd")
const PICTURE := "res://shell/art/title.webp"

## saved_when: text of when the world was saved, "" when there is no save.
func _init(ui_tokens, saved_when: String, actions: Dictionary) -> void:
	super(ui_tokens)
	name = "title"
	var picture := TextureRect.new()
	picture.texture = load(PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fill(picture)
	edge(0.62, 0.90)
	start_column()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	column.add_child(head)
	head.add_child(Emblem.new(tokens, 104))
	var words := box(head, -14)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	label(words, Text.t("game_short"), "BrandLabel")
	label(words, Text.t("game_long"), "BrandLineLabel")
	gap(18)
	if saved_when != "":
		entry("menu_continue", actions.resume)
		label(_inset(), Text.t("menu_saved_when", [saved_when]), "HintLabel")
	entry("menu_new", actions.new)
	entry("menu_settings", actions.settings)
	entry("menu_controls", actions.controls)
	entry("menu_credits", actions.credits)
	entry("menu_quit", actions.quit)

## A line under an entry, as far in as the entry's words.
func _inset() -> MarginContainer:
	var line := MarginContainer.new()
	line.add_theme_constant_override("margin_left", 18)
	line.add_theme_constant_override("margin_bottom", 6)
	column.add_child(line)
	return line

## Esc on the title does nothing: there is nowhere to go back to, and quitting should be meant.
func back() -> void:
	pass
