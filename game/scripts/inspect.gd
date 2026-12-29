extends Node
## Looking closely at one thing. RMB on an object starts it: the world around loses its colour, the thing itself keeps it and shows more of
## itself (look/reading/grey_world.gd), and a panel beside it says what the touch told (ui/inspect_panel.gd). It shows the reading as it
## was taken; it never reads again by itself, never says a number the player could not feel, and says "unknown", with the reason, for a
## thing out of reach.
##
## The world keeps running; only its picture is grey. It ends on RMB again, a cast, Esc, walking away, looking away, an open page, a load
## or a reset. The lab tells it what was read (start) and asks it to stop (stop, drop); the rest it notices itself.
const Text = preload("res://scripts/workbench_text.gd")
const Materials = preload("res://look/fx/materials.gd")
const Rules = preload("res://scripts/focus_rules.gd")
const GreyWorld = preload("res://look/reading/grey_world.gd")
const Bands = preload("res://ui/warmth_scale.gd")
## Metres the player may shift before the attention breaks.
const STEP_AWAY := 0.6
## Where a second line of the panel may point on the thing: steps around the touched place, as a share of the thing's size, for a panel on the
## right; mirrored for one on the left, so that the lines do not run across the thing. Never below it: the two lines would cross.
const SURFACE_STEPS := [Vector2(0.24, 0.24), Vector2(0.12, 0.28), Vector2(0, 0.3), Vector2(0.3, 0.06), Vector2(-0.24, 0.24), Vector2(-0.3, 0.02)]

var lab
var grey := GreyWorld.new()
## The thing looked at ("" none) and what the panel says about it.
var id := ""
var facts := {}
## 0..1, how far the grey has run out; it runs on after id is empty until the colour is back.
var amount := 0.0
## 0..1, how far the panel and the light on the thing have come.
var attention := 0.0
var _outline := PackedVector2Array()
var _surface := Vector3.INF
var _stood := Vector3.ZERO
var _age := 0.0

func _init(host) -> void:
	lab = host
	name = "inspect"
	add_child(grey)

func active() -> bool:
	return id != ""

## A thing was read just now. band is the coarse category the reading gave, "" when nothing could be read; then reason is the code why.
func start(target: String, band: String, reason: String = "") -> void:
	id = target
	_stood = lab.player.global_position
	_age = 0.0
	facts = {"title": lab._object_name(target), "material": Text.t("material_" + Materials.name_of(lab.bodies[target])), "band": band, "reason": _why_unknown(reason) if band == "" else "",
		"beat": lab.model.beat(), "unknown": (["inspect_how_warm"] if band == "" else ["inspect_exact"]) + ["inspect_inside", "inspect_weight"]}
	if band != "": lab.model.belongings.learn(lab.model.belongings.thing(target).get("kind", ""))
	var body: Node3D = lab.bodies[target]
	var box: AABB = lab.fx.box_of(body)
	var touch: Vector3 = lab._contact_place(target).target
	grey.begin(body, lab.look.parts_of(target, body), box, touch, lab.camera.global_transform, band, Bands.color(band, lab.hud.tokens))
	_surface = _other_place(body, box, touch)
	lab.hud.inspect_panel.show_facts(facts)

func _why_unknown(reason: String) -> String:
	return Text.t("read_blocked") if reason == "blocked" else Text.t("read_out_of_reach", [Text.reason(reason)])

## Ends it; the colour flows back. Returns false when there was nothing to end.
func stop() -> bool:
	if id == "": return false
	id = ""
	return true

## Ends it at once: a load or a reset is another moment.
func drop() -> void:
	stop()
	amount = 0.0
	attention = 0.0
	_apply()

func _process(delta: float) -> void:
	if id != "":
		_age += delta
		if _broken(): stop()
	if id == "" and amount == 0.0 and attention == 0.0: return
	var on := id != ""
	var calm: bool = lab.fx.limiter.reduce
	var seconds := (Rules.CALM_DRAIN if calm else Rules.DRAIN) if on else (Rules.CALM_RETURN if calm else Rules.RETURN)
	amount = move_toward(amount, float(on), delta / seconds)
	attention = move_toward(attention, float(on), delta / Rules.ATTEND)
	if on:
		_outline = outline(lab.camera, lab.bodies[id], lab.fx.box_of(lab.bodies[id]))
		lab.hud.inspect_panel.place(_outline, _age, _on_screen(grey.touched()), _on_screen(lab.bodies[id].global_transform * _surface) if _surface.is_finite() else Vector2.INF)
	_apply()

## True when the player has turned to something else.
func _broken() -> bool:
	if not is_instance_valid(lab.bodies.get(id)) or lab.hud.help.visible or (lab.workbench != null and lab.workbench.is_open): return true
	if lab.player.global_position.distance_to(_stood) > STEP_AWAY: return true
	return not _in_view(lab.bodies[id].global_position) and not _in_view(grey.touched())

func _in_view(at: Vector3) -> bool:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(_on_screen(at))

func _on_screen(at: Vector3) -> Vector2:
	return Vector2.INF if lab.camera.is_position_behind(at) else lab.camera.unproject_position(at)

func _apply() -> void:
	var eased := smoothstep(0.0, 1.0, attention)
	lab.fx.feel.closer = eased
	lab.hud.inspect_panel.set_shown(eased)
	lab.hud.set_inspecting(eased)
	grey.show_state(amount, eased, lab.fx.limiter.reduce)

## A visible place on the thing away from the touched one, in its own space, for the line that speaks of what it is made of; INF without one.
func _other_place(body: Node3D, box: AABB, touch: Vector3) -> Vector3:
	var eye: Vector3 = lab.camera.global_position
	var span := minf(box.size.length() * 0.7, eye.distance_to(touch) * 0.5)
	var hull := outline(lab.camera, body, box)
	var side := 1.0 if hull.is_empty() or lab.hud.inspect_panel.stands_right(lab.hud.inspect_panel.around(hull)) else -1.0
	for step: Vector2 in SURFACE_STEPS:
		var toward: Vector3 = touch + (lab.camera.global_basis.x * step.x * side + lab.camera.global_basis.y * step.y) * span
		var hit: Dictionary = lab._ray(eye, eye + (toward - eye) * 1.6, [lab.player.get_rid()])
		if hit.get("collider") == body: return body.global_transform.affine_inverse() * hit.position
	return Vector3.INF

## The outline of an object on the screen: the hull of its box's corners, clockwise or not, without a repeated end point.
static func outline(camera: Camera3D, body: Node3D, box: AABB) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 8:
		var corner := body.global_transform * box.get_endpoint(i)
		if not camera.is_position_behind(corner): points.append(camera.unproject_position(corner))
	if points.size() < 3: return points
	var hull := Geometry2D.convex_hull(points)
	hull.remove_at(hull.size() - 1)
	return hull
