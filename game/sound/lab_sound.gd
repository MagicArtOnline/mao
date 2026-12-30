extends Node
## Everything the world of the lab sounds like. The lab calls step() once each physics step, play() with what a spell did, and drop() when
## a load or a reset makes another moment of it. Nothing here is a rule, nothing is saved, and nothing is told by sound alone.
const Voices = preload("res://sound/voices.gd")
const Buses = preload("res://sound/buses.gd")
const BodySounds = preload("res://sound/body_sounds.gd")
const SpellSounds = preload("res://sound/spell_sounds.gd")
const ThingSounds = preload("res://sound/thing_sounds.gd")
const ItemSounds = preload("res://sound/item_sounds.gd")
const AirSounds = preload("res://sound/air_sounds.gd")
const Surroundings = preload("res://sound/surroundings.gd")
const Materials = preload("res://look/fx/materials.gd")
## Where the ears are on the way from the character's head to the camera: the world turns with the picture, and near things stay near.
const EARS := 0.45
## The voice of a thing that is looked at closely, by what it is made of: the same tone, higher or lower.
const READ_PITCH := {"stone": 0.75, "wood": 1.0, "cloth": 1.125, "clay": 1.25, "metal": 1.5}

## Something of the lab that the interface answers to: "save", "load", "refused_io".
signal told(what: String)

## Nothing begins while this is set: the loading screen shows every spell once (shell/warm_up.gd).
var deaf := false
var voices := Voices.new(24, 10)
var body: BodySounds
var spells: SpellSounds
var things: ThingSounds
var items: ItemSounds
var air: AirSounds
var surroundings: Surroundings
var ears := AudioListener3D.new()
var _lab
var _reading := ""

func _init(lab) -> void:
	name = "sound"
	_lab = lab
	add_child(voices)
	add_child(ears)
	voices.warm_up()
	body = BodySounds.new(lab, voices)
	spells = SpellSounds.new(lab, voices)
	things = ThingSounds.new(lab, voices)
	items = ItemSounds.new(voices)
	air = AirSounds.new(lab, voices)
	surroundings = Surroundings.new(lab)

func _ready() -> void:
	ears.make_current()

func _exit_tree() -> void:
	Buses.set_air(0.0, 0.0, 0.0)

func step(delta: float) -> void:
	if deaf: return
	var camera: Camera3D = _lab.camera
	ears.global_transform = Transform3D(camera.global_basis.orthonormalized(), _lab.view.eye().lerp(camera.global_position, EARS))
	body.step(delta)
	spells.step(delta)
	things.step(delta)
	surroundings.step(delta)
	air.step(delta, surroundings.closed)
	_read()

func play(events: Array) -> void:
	if deaf: return
	if events.any(func(e: Dictionary) -> bool: return e.kind != "read"): body.reach_out()
	spells.play(events)

## The spade cuts ground away or puts it back.
func work(tool: String, at: Vector3) -> void:
	voices.play("dig" if tool == "cut" else "fill", at)

func drop() -> void:
	voices.clear()
	body.drop()
	spells.drop()
	things.drop()
	_reading = ""

## The closer look: the world draws back (surroundings.gd) and the thing itself has one still voice.
func _read() -> void:
	var id: String = _lab.inspect.id
	if (id == "") != (_reading == ""): voices.play_flat("read_open" if id != "" else "read_close")
	_reading = id
	var out := {}
	if id != "" and is_instance_valid(_lab.bodies.get(id)):
		out["read:" + id] = {"sound": "read_tone", "level": _lab.inspect.attention, "at": _lab.bodies[id].global_position, "pitch": READ_PITCH[Materials.name_of(_lab.objects[id])]}
	voices.hold("read", out)
