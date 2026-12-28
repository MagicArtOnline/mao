extends Container
## The desk the step cards lie on. Columns follow what feeds what (sources left, their users to the right), and every
## connection is a drawn line under the cards: thick for the order of events, thin for values. The lines of the card being
## edited are drawn again, bright, over the cards, so they can be followed all the way. Placement is worked out here from the edges and is never saved.
const SpellCard = preload("res://ui/spell_card.gd")
const COLUMN_GAP := 44.0
const ROW_GAP := 16.0
const PAD := 18.0
const FLOW := "Flow"
var tokens
var _edges: Array = []  # [{from: [id, port], to: [id, port], flow: bool}]
var _columns: Array = []  # [[card, ...], ...]
var _active := ""
var _lifted := Control.new()

func _init(ui_tokens) -> void:
	tokens = ui_tokens
	sort_children.connect(_place)
	_lifted.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lifted.draw.connect(_draw_lifted)
	add_child(_lifted, false, Node.INTERNAL_MODE_BACK)

func _ready() -> void:
	get_viewport().gui_focus_changed.connect(_on_focus)

## The cards are children in document order (which is also the keyboard order); state is the editor model's.
func arrange(state: Dictionary) -> void:
	var kinds := {}
	for node in state.nodes:
		for out in node.outputs: kinds["%s.%s" % [node.id, out.name]] = out.type
	_edges = state.edges.map(func(e: Dictionary) -> Dictionary:
		return {"from": [e.from.get_slice(".", 0), e.from.get_slice(".", 1)], "to": [e.to.get_slice(".", 0), e.to.get_slice(".", 1)], "flow": kinds.get(e.from, "") == FLOW})
	_active = ""
	_columns = _make_columns(state.nodes.map(func(n: Dictionary) -> String: return n.id))
	update_minimum_size()
	queue_sort()

func card(id: String) -> SpellCard:
	return get_node_or_null("card_" + id)

func _make_columns(ids: Array) -> Array:
	var depth := {}
	for id in ids: _depth(id, depth, {})
	# a source nothing feeds (a value, an anchor) lies just left of its first user instead of far away in column 0
	for id in ids:
		var users := _edges.filter(func(e: Dictionary) -> bool: return e.from[0] == id)
		if users.is_empty() or _edges.any(func(e: Dictionary) -> bool: return e.to[0] == id): continue
		depth[id] = maxi(users.map(func(e: Dictionary) -> int: return depth[e.to[0]]).min() - 1, 0)
	var columns: Array = []
	for id in ids:
		while columns.size() <= depth[id]: columns.append([])
		columns[depth[id]].append(id)
	# within a column, a card lies near the cards that feed it or use it
	var row := {}
	for sweep in 3:
		for column in columns:
			for i in column.size(): row[column[i]] = _neighbour_row(column[i], row, i) if sweep > 0 else float(i)
			column.sort_custom(func(a: String, b: String) -> bool: return row[a] < row[b])
			for i in column.size(): row[column[i]] = float(i)
	return columns.map(func(column: Array) -> Array: return column.map(card))

func _depth(id: String, depth: Dictionary, on_path: Dictionary) -> int:
	if depth.has(id): return depth[id]
	if on_path.has(id): return 0  # a loop: the validator names it, the board only has to stay finite
	on_path[id] = true
	var deepest := 0
	for e in _edges:
		if e.to[0] == id: deepest = maxi(deepest, _depth(e.from[0], depth, on_path) + 1)
	on_path.erase(id)
	depth[id] = deepest
	return deepest

func _neighbour_row(id: String, row: Dictionary, fallback: int) -> float:
	var sum := 0.0
	var count := 0
	for e in _edges:
		var other: String = e.from[0] if e.to[0] == id else (e.to[0] if e.from[0] == id else "")
		if other != "" and row.has(other):
			sum += row[other]
			count += 1
	return sum / count + fallback * 0.01 if count > 0 else float(fallback)

func _get_minimum_size() -> Vector2:
	var tallest := 0.0
	for column in _columns:
		var height := PAD * 2.0 - ROW_GAP
		for c in column: height += c.get_combined_minimum_size().y + ROW_GAP
		tallest = maxf(tallest, height)
	return Vector2(PAD * 2.0 + _columns.size() * (SpellCard.WIDTH + COLUMN_GAP) - COLUMN_GAP, tallest)

func _place() -> void:
	for x in _columns.size():
		var y := PAD
		for c in _columns[x]:
			var height: float = c.get_combined_minimum_size().y
			fit_child_in_rect(c, Rect2(PAD + x * (SpellCard.WIDTH + COLUMN_GAP), y, SpellCard.WIDTH, height))
			y += height + ROW_GAP
	_redraw.call_deferred()

func _redraw() -> void:
	queue_redraw()
	_lifted.queue_redraw()
	for c in get_children(): c.queue_redraw()

func _on_focus(control: Control) -> void:
	var id := ""
	for c in get_children():
		if c.is_ancestor_of(control): id = c.node.id
	if id == _active: return
	_active = id
	_lifted.queue_redraw()

func _draw() -> void:
	for e in _edges: _wire(self, e, Color(tokens.accent if e.flow else tokens.text_dim, 0.85), 3.6 if e.flow else 1.6)

func _draw_lifted() -> void:
	for e in _edges:
		if _active in [e.from[0], e.to[0]]: _wire(_lifted, e, tokens.accent.lightened(0.45), 4.2 if e.flow else 2.4)

func _wire(canvas: Control, e: Dictionary, tint: Color, width: float) -> void:
	var from_card := card(e.from[0])
	var to_card := card(e.to[0])
	if from_card == null or to_card == null: return
	var a := from_card.joint("out", e.from[1])
	var b := to_card.joint("in", e.to[1])
	var reach := clampf(absf(b.x - a.x) * 0.5, 28.0, 120.0)
	var curve := Curve2D.new()
	curve.add_point(a, Vector2.ZERO, Vector2(reach, 0))
	curve.add_point(b, Vector2(-reach, 0), Vector2.ZERO)
	var line := curve.tessellate(5, 3.0)
	canvas.draw_polyline(line, Color(0, 0, 0, 0.5), width + 3.0, true)
	canvas.draw_polyline(line, tint, width, true)
