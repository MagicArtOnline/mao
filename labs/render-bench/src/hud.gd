extends CanvasLayer
## Screens of the bench: start, progress, results, free-look help. Drawn with plain style boxes, no images.

const INK := Color(0.93, 0.89, 0.80)
const DIM := Color(0.70, 0.67, 0.61)
const BRONZE := Color(0.72, 0.56, 0.33)
const PANEL := Color(0.075, 0.08, 0.10, 0.88)
const BAD := Color(0.98, 0.52, 0.38)

signal chosen(action: String)

var _screen: Control
var _progress: ProgressBar
var _progress_title: Label
var _progress_sub: Label
var _live: Label


class Frame extends PanelContainer:
	## A dark plate with a thin bronze line and cut corners.
	func _draw() -> void:
		var r := Rect2(Vector2(7, 7), size - Vector2(14, 14))
		var k := 16.0
		var a := r.position
		var b := r.end
		var pts := PackedVector2Array([Vector2(a.x + k, a.y), Vector2(b.x - k, a.y), Vector2(b.x, a.y + k), Vector2(b.x, b.y - k),
			Vector2(b.x - k, b.y), Vector2(a.x + k, b.y), Vector2(a.x, b.y - k), Vector2(a.x, a.y + k), Vector2(a.x + k, a.y)])
		draw_polyline(pts, Color(0.72, 0.56, 0.33, 0.65), 1.5, true)
		for c in [Vector2(a.x + k * 0.5, a.y + k * 0.5), Vector2(b.x - k * 0.5, a.y + k * 0.5), Vector2(b.x - k * 0.5, b.y - k * 0.5), Vector2(a.x + k * 0.5, b.y - k * 0.5)]:
			draw_set_transform(c, PI * 0.25)
			draw_rect(Rect2(-3, -3, 6, 6), Color(0.72, 0.56, 0.33, 0.9))
			draw_set_transform(Vector2.ZERO, 0.0)


func _box(col: Color, border := 0, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(3)
	s.set_border_width_all(border)
	s.border_color = BRONZE
	s.set_content_margin_all(pad)
	return s


func _label(text: String, size: int, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(text: String, action: String, first := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_stylebox_override("normal", _box(Color(0.15, 0.145, 0.14), 1, 14))
	b.add_theme_stylebox_override("hover", _box(Color(0.27, 0.22, 0.155), 1, 14))
	b.add_theme_stylebox_override("pressed", _box(Color(0.38, 0.28, 0.16), 1, 14))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 3, 14))
	b.pressed.connect(func(): chosen.emit(action))
	if first:
		b.ready.connect(b.grab_focus)
	return b


func _frame(pad: int) -> Array:
	var f := Frame.new()
	f.add_theme_stylebox_override("panel", _box(PANEL, 0, pad))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	f.add_child(v)
	return [f, v]


func clear() -> void:
	if _screen:
		_screen.queue_free()
	_screen = null
	_live = null
	_progress = null


func _new_screen() -> Control:
	clear()
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	return _screen


func start_screen(lines: PackedStringArray, problem: String, can_run: bool) -> void:
	var root := _new_screen()
	var p := _frame(44)
	p[0].position = Vector2(90, 150)
	p[0].custom_minimum_size = Vector2(820, 0)
	root.add_child(p[0])
	var v: VBoxContainer = p[1]
	v.add_child(_label("The Measuring Station", 54))
	v.add_child(_label("MAO render bench: how fast is this picture on your card?", 24, DIM))
	for l in lines:
		v.add_child(_label(l, 21, DIM))
	if problem != "":
		var w := _label(problem, 25, BAD)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w.custom_minimum_size.x = 720
		v.add_child(w)
	if can_run:
		_live = _label("", 24, BRONZE)
		v.add_child(_live)
		v.add_child(_button("Measure now (about 3 minutes)", "run", true))
	v.add_child(_button("Free look: walk around, switch effects", "look", not can_run))
	v.add_child(_button("Quit", "quit"))


func progress_screen() -> void:
	var root := _new_screen()
	var p := _frame(24)
	p[0].position = Vector2(40, 930)
	p[0].custom_minimum_size = Vector2(700, 0)
	root.add_child(p[0])
	var v: VBoxContainer = p[1]
	v.add_theme_constant_override("separation", 8)
	_progress_title = _label("", 26)
	_progress_sub = _label("", 19, DIM)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(640, 10)
	_progress.add_theme_stylebox_override("background", _box(Color(0.2, 0.19, 0.18)))
	_progress.add_theme_stylebox_override("fill", _box(BRONZE))
	v.add_child(_progress_title)
	v.add_child(_progress)
	v.add_child(_progress_sub)


func progress(title: String, sub: String, done: float) -> void:
	if _progress:
		_progress_title.text = title
		_progress_sub.text = sub
		_progress.value = done * 100.0


func live(text: String) -> void:
	if _live and _live.text != text:
		_live.text = text


func results_screen(r: Dictionary, where: String, problem: String) -> void:
	var root := _new_screen()
	var p := _frame(32)
	p[0].position = Vector2(60, 24)
	p[0].custom_minimum_size = Vector2(1800, 0)
	root.add_child(p[0])
	var v: VBoxContainer = p[1]
	v.add_theme_constant_override("separation", 7)
	var bad: bool = problem != "" or not r.valid_for_performance
	v.add_child(_label("Results" if r.status == "complete" else "Results (%s)" % str(r.status).replace("_", " "), 34))
	v.add_child(_label("%s, %s on %s, picture %s" % [r.renderer.adapter, r.renderer.method, r.renderer.driver, r.run.render_resolution], 20, DIM))
	for n in r.notes:
		v.add_child(_label(str(n), 20, BAD if bad else DIM))
	if problem != "":
		v.add_child(_label(problem, 20, BAD))
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 1)
	v.add_child(g)
	for h in ["Setup (times in ms)", "average", "95 %", "99 %", "vs base", "GPU", "pictures/s", "draws", "video memory"]:
		var hl := _label(h, 18, BRONZE)
		if g.get_child_count() > 0:
			hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(hl)
	for s in r.segments:
		var over: bool = s.frame_ms.avg > 16.67
		var cells := [s.label, "%.2f" % s.frame_ms.avg, "%.2f" % s.frame_ms.p95, "%.2f" % s.frame_ms.p99, "%+.2f" % s.avg_ms_vs_base,
			"%.2f" % s.gpu_ms.avg, "%.0f" % (1000.0 / maxf(s.frame_ms.avg, 0.001)), str(s.draw_calls), "%.0f MB" % s.video_mem_mb]
		for i in cells.size():
			var l := _label(cells[i], 18, BAD if over and i == 1 else INK)
			if i > 0:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.custom_minimum_size.x = 96
			g.add_child(l)
	if r.terrain_edit.has("edit_only"):
		v.add_child(_label("Digging with SDFGI on: worst frame %.1f ms after the edit alone, %.1f ms when bounce light is rebuilt (normal frame %.1f ms)" % [
			r.terrain_edit.edit_only.worst_ms, r.terrain_edit.edit_and_toggle.worst_ms, r.terrain_edit.median_frame_ms], 19))
	if where != "":
		v.add_child(_label("Saved in: " + where, 20, BRONZE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	if where != "":
		row.add_child(_button("Open the results folder", "folder", true))
		row.add_child(_button("Copy as text", "copy"))
	row.add_child(_button("Free look", "look"))
	row.add_child(_button("Quit", "quit"))


func look_screen() -> void:
	var root := _new_screen()
	var p := _frame(24)
	p[0].position = Vector2(30, 30)
	root.add_child(p[0])
	_live = _label("", 19)
	p[1].add_child(_live)
