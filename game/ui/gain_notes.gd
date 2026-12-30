extends VBoxContainer
## What just went into the bag, at the side of the view: picture, name, how many. The newest is lowest; the same kind counts up.
const Handling = preload("res://items/handling.gd")
const Pictures = preload("res://ui/item_pictures.gd")
const ThemeBuilder = preload("res://ui/theme_builder.gd")
const SHOWN_SECONDS := 3.2
const COME := 0.16
const GO := 0.35
const MOST := 5
var tokens
var _notes: Array[Dictionary] = []

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 6)

func gained(kind: String, count: int, in_all: int) -> void:
	for note in _notes:
		if note.kind == kind and note.left > GO:
			note.count += count
			note.left = SHOWN_SECONDS
			_write(note, in_all)
			return
	var note := _make(kind)
	note.count = count
	_write(note, in_all)
	_notes.append(note)
	add_child(note.box)
	if _notes.size() > MOST: _notes[_notes.size() - MOST - 1].left = minf(_notes[_notes.size() - MOST - 1].left, GO)

func clear() -> void:
	for note in _notes: note.box.queue_free()
	_notes.clear()

func texts() -> Array: return _notes.map(func(note: Dictionary) -> String: return note.label.text)

func _make(kind: String) -> Dictionary:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.modulate.a = 0.0
	box.add_theme_stylebox_override("panel", ThemeBuilder.plate(tokens, Color(tokens.ink, 0.72), Color(tokens.line, 0.35), 8, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	box.add_child(row)
	var picture := TextureRect.new()
	picture.texture = Pictures.of(kind)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(38, 38)
	row.add_child(picture)
	var label := Label.new()
	row.add_child(label)
	var all := Label.new()
	all.theme_type_variation = "HintLabel"
	row.add_child(all)
	return {"kind": kind, "count": 0, "left": SHOWN_SECONDS, "box": box, "label": label, "all": all}

func _write(note: Dictionary, in_all: int) -> void:
	note.label.text = "%s  +%d" % [Handling.title(note.kind), note.count]
	note.all.text = str(in_all) + " "
	note.all.visible = in_all > note.count

func _process(delta: float) -> void:
	for note in _notes.duplicate():
		note.left -= delta
		var coming: float = clampf((SHOWN_SECONDS - note.left) / COME, 0.0, 1.0)
		note.box.modulate.a = move_toward(note.box.modulate.a, 0.0 if note.left < GO else 1.0, delta / (GO if note.left < GO else COME))
		note.box.position.x = lerpf(-18.0, 0.0, coming)
		if note.left <= 0.0:
			_notes.erase(note)
			note.box.queue_free()
