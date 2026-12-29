extends RefCounted
## Puts the drawing of a thing (item_shapes.gd) together with a look's surfaces: for the world, the hand, the bag page and the icons.
const Shapes = preload("res://look/item_shapes.gd")
const FxTokens = preload("res://look/fx/fx_tokens.gd")
## The surfaces a look may bring its own for (look.gd item_surface), and what is taken without one: colour, roughness, metal.
const PLAIN := {
	"stone": [Color("85827b"), 0.85, 0.0], "slate": [Color("5d646e"), 0.8, 0.0], "wood": [null, 0.85, 0.0], "leaf": [null, 0.75, 0.0], "clay": [Shapes.CLAY, 0.55, 0.0],
	"earth": [Shapes.SOIL, 0.95, 0.0], "iron": [null, 0.5, 0.6], "cloth": [null, 0.95, 0.0], "spent_crystal": [Color("5b6068"), 0.35, 0.2],
}
const LIGHT_COLOR := Color(1.0, 0.72, 0.42)
static var _meshes := {}

## The meshes of a thing under a new node. amount and rooted as in item_shapes.gd.
static func node(look: RefCounted, kind: String, seed_value := 0, amount := 1, rooted := false, shadow := true) -> Node3D:
	var out := Node3D.new()
	for part in _parts(kind, seed_value, amount, rooted):
		var mesh := MeshInstance3D.new()
		mesh.mesh = part[0]
		mesh.material_override = surface(look, part[1])
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not part[1] in ["flame", "pane"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mesh)
	return out

## Things of a kind share their meshes.
static func _parts(kind: String, seed_value: int, amount: int, rooted: bool) -> Array:
	var step := amount if rooted or kind == "earth" else 1
	var key := "%s %d %d %s" % [kind, seed_value, step, rooted]
	if not _meshes.has(key): _meshes[key] = Shapes.parts(kind, seed_value, step, rooted)
	return _meshes[key]

static func surface(look: RefCounted, name: String) -> Material:
	var own: Material = look.item_surface(name) if look != null else null
	return own if own != null else _plain(name)

static var _plains := {}
static func _plain(name: String) -> Material:
	if _plains.has(name): return _plains[name]
	var out: Material
	match name:
		"crystal":
			var glass := ShaderMaterial.new()
			glass.shader = preload("res://look/places/splinter.gdshader")
			var tokens := FxTokens.new()
			glass.set_shader_parameter("mana", tokens.mana)
			glass.set_shader_parameter("deep", tokens.mana_deep)
			out = glass
		"flame":
			var flame := StandardMaterial3D.new()
			flame.albedo_color = Color(0.5, 0.3, 0.12)
			flame.emission_enabled = true
			flame.emission = Color(1.0, 0.66, 0.30)
			flame.emission_energy_multiplier = 3.2
			out = flame
		"pane":
			var pane := StandardMaterial3D.new()
			pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pane.albedo_color = Color(1.0, 0.80, 0.52, 0.20)
			pane.roughness = 0.35
			pane.emission_enabled = true
			pane.emission = Color(1.0, 0.62, 0.28)
			pane.emission_energy_multiplier = 0.30
			pane.cull_mode = BaseMaterial3D.CULL_DISABLED
			out = pane
		_:
			var row: Array = PLAIN.get(name, PLAIN.wood)
			var plain := StandardMaterial3D.new()
			plain.vertex_color_use_as_albedo = row[0] == null
			plain.vertex_color_is_srgb = true
			if row[0] != null: plain.albedo_color = row[0]
			plain.roughness = row[1]
			plain.metallic = row[2]
			out = plain
	_plains[name] = out
	return out

## The light a lantern gives; it belongs to the node of the lantern.
static func lamp() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "lamp"
	light.light_color = LIGHT_COLOR
	light.light_energy = 1.15
	light.omni_range = 7.5
	light.omni_attenuation = 1.5
	light.position = Shapes.FLAME
	return light
