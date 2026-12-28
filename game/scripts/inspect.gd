extends CanvasLayer
## Looking closely at one thing. RMB on an object starts it: the view leans in a little, everything else goes soft and dim, and a panel beside the
## object says what the touch told (ui/inspect_panel.gd). It shows the reading as it was taken; it never reads again by itself, never
## says a number the player could not feel, and says "unknown", with the reason, for a thing out of reach.
##
## The world keeps running. It ends on RMB again, a cast, Esc, walking away, looking away, an open page, a load or a reset.
## The lab tells it what was read (start) and asks it to stop (stop, drop); the rest it notices itself.
const Text = preload("res://scripts/workbench_text.gd")
const Materials = preload("res://look/fx/materials.gd")
## Seconds to lean in and out.
const EASE := 0.25
## Metres the player may shift before the attention breaks.
const STEP_AWAY := 0.6
const MAX_CORNERS := 8

var lab
var lens := ColorRect.new()
## The thing looked at ("" none) and what the panel says about it.
var id := ""
var facts := {}
## 0..1, how far the view has leaned in; it runs on after id is empty until the view is normal again.
var amount := 0.0
var _outline := PackedVector2Array()
var _stood := Vector3.ZERO
var _age := 0.0

func _init(host) -> void:
	lab = host
	name = "inspect"
	layer = 0  # over the world, under the HUD
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/inspect_lens.gdshader")
	lens.material = material
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens.visible = false
	add_child(lens)
	lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func active() -> bool:
	return id != ""

## A thing was read just now. band is the coarse category the reading gave, "" when nothing could be read; then reason is the code why.
func start(target: String, band: String, reason: String = "") -> void:
	id = target
	_stood = lab.player.global_position
	_age = 0.0
	facts = {"title": lab._object_name(target), "material": Text.t("material_" + Materials.name_of(lab.objects[target])), "band": band, "reason": Text.t("read_out_of_reach", [Text.reason(reason)]) if band == "" else "",
		"beat": lab.model.beat(), "unknown": (["inspect_how_warm"] if band == "" else ["inspect_exact"]) + ["inspect_inside", "inspect_weight"]}
	lab.hud.inspect_panel.show_facts(facts)
	lab.hud.set_inspecting(true)

## Ends it; the view eases back. Returns false when there was nothing to end.
func stop() -> bool:
	if id == "": return false
	id = ""
	lab.hud.set_inspecting(false)
	return true

## Ends it at once: a load or a reset is another moment.
func drop() -> void:
	stop()
	amount = 0.0
	_apply()

func _process(delta: float) -> void:
	if id != "":
		_age += delta
		if _broken(): stop()
	if id == "" and amount == 0.0: return
	amount = move_toward(amount, 1.0 if id != "" else 0.0, delta / EASE)
	if id != "":
		_outline = outline(lab.camera, lab.objects[id], lab.fx.box_of(lab.objects[id]))
		lab.hud.inspect_panel.place(_outline, _age)
	_apply()

## True when the player has turned to something else.
func _broken() -> bool:
	if not is_instance_valid(lab.objects.get(id)) or lab.hud.help.visible or (lab.workbench != null and lab.workbench.is_open): return true
	if lab.player.global_position.distance_to(_stood) > STEP_AWAY: return true
	var at: Vector3 = lab.objects[id].global_position
	if lab.camera.is_position_behind(at): return true
	return not Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(lab.camera.unproject_position(at))

func _apply() -> void:
	var eased := smoothstep(0.0, 1.0, amount)
	lab.fx.feel.closer = eased
	lab.hud.inspect_panel.set_shown(eased)
	lens.visible = amount > 0.0
	if not lens.visible: return
	var corners := _outline.duplicate()
	corners.resize(MAX_CORNERS)
	var material: ShaderMaterial = lens.material
	material.set_shader_parameter("amount", eased)
	material.set_shader_parameter("count", mini(_outline.size(), MAX_CORNERS))
	material.set_shader_parameter("corners", corners)
	material.set_shader_parameter("view", get_viewport().get_visible_rect().size)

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
