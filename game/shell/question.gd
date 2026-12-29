extends "res://shell/menu_page.gd"
## A question that has to be answered before the game goes on. Esc is always "no".

## answers: [[text key, Callable], ...]; the first is the safe or most likely one and has the focus. "Cancel" is added.
func _init(ui_tokens, heading: String, words: String, answers: Array) -> void:
	super(ui_tokens)
	name = "question"
	shade()
	var parts := sheet(heading, 520.0, false)
	label(parts[0], words, "BodyLabel", true)
	var space := Control.new()
	space.custom_minimum_size.y = 6
	parts[0].add_child(space)
	for answer in answers:
		var choice := button(parts[1], Text.t(answer[0]), func() -> void:
			closed.emit()
			answer[1].call(), "PrimaryButton" if first == null else "")
		if first == null: first = choice
	var cancel := button(parts[1], Text.t("menu_cancel"), back)
	if first == null: first = cancel
