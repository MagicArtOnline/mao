extends RefCounted
## Joins the lab to the generated world around it (land/LandStream.cs): chooses whether there is one, tells it where the player is,
## holds the player where the ground is still being made, and puts the lab away while the player is far from it.
##
## Everything of the lab keeps its place in the scene, which is also its place in a save. When the player is far away the scene's origin
## moves to them; the lab then lies outside the scene, so it is hidden and stands still until they come back.
const LandStream = preload("res://land/LandStream.cs")
const CHOICES := ["open", "closed"]
## The land when nothing asks for another one. Open land draws more than the closed scenery and has not been timed on a real
## graphics card yet; closed stays available to compare the two.
const DEFAULT := "open"
## Asks for a land when starting an exported build: MAO-Lab.exe -- --land=closed
const ARGUMENT := "--land="
## The world everybody gets. Proposed, not decided.
const SEED := 16
## Set by a test before the world is built.
static var forced := ""

var stream: Node3D
## False while the scene's origin is not at the lab.
var at_lab := true
var _world: Node3D
var _parked: Array[Node3D] = []

static func requested() -> String:
	var asked := forced
	for argument in OS.get_cmdline_user_args():
		if asked == "" and argument.begins_with(ARGUMENT): asked = argument.trim_prefix(ARGUMENT)
	if asked == "": asked = OS.get_environment("MAO_LAND")
	if asked == "": asked = str(ProjectSettings.get_setting("mao/land/name", DEFAULT))
	if asked in CHOICES: return asked
	push_warning("Unknown land '%s'; using %s" % [asked, DEFAULT])
	return DEFAULT

## Null when the closed scenery is asked for or the look cannot dress open land. Call it before the look builds its ground.
static func create(world: Node3D, look: RefCounted) -> RefCounted:
	if requested() != "open": return null
	var land: RefCounted = new()
	return land if land._setup(world, look) else null

func _setup(world: Node3D, look: RefCounted) -> bool:
	_world = world
	stream = LandStream.new()
	var dress: Object = look.dress_land(stream.HeightAt)
	if dress == null:
		stream.free()
		return false
	var hole: Rect2 = look.own_ground()
	stream.name = "land"
	stream.Setup(SEED, dress, hole)
	world.add_child(stream)
	return true

## Call before the player moves. True when the player has to wait for the ground.
func hold(player: CharacterBody3D, camera: Camera3D) -> bool:
	var move: Vector3 = stream.Recentre(player.global_position)
	if move != Vector3.ZERO: _shift(player, move)
	stream.Follow(player.global_position, -camera.global_basis.z, player.velocity)
	return stream.Holds(player.global_position, player.velocity)

## True when the player is deeper than any cave, which only a fault can bring about.
func fell_out(player: Node3D) -> bool:
	return Engine.get_physics_frames() % 30 == 0 and player.position.y < stream.HeightAt(player.position.x, player.position.z) - 120.0

## The place of the player at the lab's own coordinates, for whatever is saved. Far away that is too coarse to stand on, and a save
## brings the player back to the lab anyway, so there it is the start.
func place_to_save(player: CharacterBody3D, start: Transform3D) -> Transform3D:
	return player.transform if at_lab else start

## Brings the scene back to the lab before the player is put there.
func return_to_lab() -> void:
	stream.ReturnHome()
	_present(true)

func _shift(player: Node3D, move: Vector3) -> void:
	player.position += move
	player.reset_physics_interpolation()
	_present(stream.Origin() == Vector2i.ZERO)

func _present(here: bool) -> void:
	if here == at_lab: return
	at_lab = here
	_world.look.show_site(here)
	if _world.fx != null: _world.fx.clear()
	if _world.inspect != null: _world.inspect.drop()
	if here:
		for node in _parked:
			node.process_mode = Node.PROCESS_MODE_INHERIT
			node.show()
		_parked.clear()
		_world.hang_up()
		_world.fx.set_waits(_world.model.waits())
		return
	for node in _world.get_children():
		if node is Node3D and node != stream and node != _world.player and node != _world.fx and node.visible and not node in _world.environment_nodes.nodes:
			node.hide()
			node.process_mode = Node.PROCESS_MODE_DISABLED
			_parked.append(node)
