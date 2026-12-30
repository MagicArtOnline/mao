extends Node
## Plays the sounds of sound_table.gd by name. It keeps the number of sounds at once in bounds, never starts the same sound twice in one
## moment, never plays the same variation twice in a row, and lets a sound that has to go fade instead of cutting it off.
## A sound has begun; for tests and for tools/sound/tour.gd.
signal started(sound: String, placed: bool)

const Table = preload("res://sound/sound_table.gd")
const Buses = preload("res://sound/buses.gd")
## Players kept free for what starts while a sound that was pushed out still fades.
const SPARE := 4
## Seconds a sound takes to go when it is pushed out.
const GIVE_WAY := 0.05
const SILENT := -80.0
## A held sound begins above this level.
const FAINT := 0.03
## The most a held sound may change its pitch in a second, as a share.
const BEND := 1.2

class Voice:
	var name := ""
	var player: Node       # AudioStreamPlayer or AudioStreamPlayer3D
	var rank := 0
	var db := 0.0
	var level := 1.0       # 0..1, on its way to target
	var target := 1.0
	var seconds := 0.05    # for the whole way
	var held := false
	var placed := false
	var pitch := 1.0

## The world's sounds stop with the world; those of the menus must not.
var random := RandomNumberGenerator.new()
var _voices: Array[Voice] = []
## The players that wait for a sound: those with a place, those without. Made once, so playing makes and frees nothing.
var _free := {true: [], false: []}
var _most := {}
var _loops := {}           # key -> Voice
var _groups := {}          # group -> {key: true}
var _streams := {}
var _last := {}            # name -> seconds when it last started
var _last_file := {}
var _before := 0

## How many sounds may be heard at once with a place and without one, loops counted; one more takes the place of the least important.
func _init(placed: int, flat: int) -> void:
	name = "voices"
	Buses.ensure()
	_most = {true: placed, false: flat}
	for i in (placed + SPARE if placed > 0 else 0): _free[true].append(_placed_player())
	for i in flat + SPARE: _free[false].append(AudioStreamPlayer.new())
	for player in _free[true] + _free[false]: add_child(player)

static func _placed_player() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.panning_strength = 0.8
	return player

func _exit_tree() -> void:
	for voice in _voices: voice.player.stop()

## Starts a sound at a place. db and pitch come on top of the table's. False when it was not started.
func play(sound: String, at: Vector3, db: float = 0.0, pitch: float = 1.0) -> bool:
	return _start(sound, at, db, pitch) != null

## Starts a sound that has no place.
func play_flat(sound: String, db: float = 0.0, pitch: float = 1.0) -> bool:
	return _start(sound, Vector3.INF, db, pitch) != null

## Fades every sounding one of a name.
func hush(sound: String, seconds: float = GIVE_WAY) -> void:
	for voice in _voices:
		if voice.name == sound: _let_go(voice, seconds)

## What sounds for as long as it is held: wanted is {key: {sound, level 0..1, at (without: no place), pitch, bus}}. Every call says the
## whole truth for its group: what is not in it any more fades away.
func hold(group: String, wanted: Dictionary) -> void:
	for key in _groups.get(group, {}):
		if not wanted.has(key) and _loops.has(key): _loops[key].target = 0.0
	_groups[group] = {}
	for key in wanted:
		var want: Dictionary = wanted[key]
		_groups[group][key] = true
		var voice: Voice = _loops.get(key)
		if voice == null:
			if want.level < FAINT: continue
			voice = _start(want.sound, want.get("at", Vector3.INF), 0.0, want.get("pitch", 1.0), true)
			if voice == null: continue
			_loops[key] = voice
		voice.target = clampf(want.level, 0.0, 1.0)
		voice.pitch = Table.row(voice.name).pitch * want.get("pitch", 1.0)
		if want.has("at"): voice.player.global_position = want.at
		if want.has("bus") and voice.player.bus != StringName(want.bus): voice.player.bus = want.bus

## Everything goes, quickly but without a click.
func clear() -> void:
	for voice in _voices: _let_go(voice, GIVE_WAY * 2.0)
	_groups.clear()

func sounding(sound: String = "") -> int:
	return _voices.filter(func(v: Voice) -> bool: return (sound == "" or v.name == sound) and v.target > 0.0).size()

## How loud a held sound is now, 0 to 1.
func level_of(key: String) -> float:
	return _loops[key].level if _loops.has(key) else 0.0

func _start(sound: String, at: Vector3, db: float, pitch: float, held: bool = false) -> Voice:
	var row := Table.row(sound)
	if row.is_empty():
		push_error("no sound of the name '%s'" % sound)
		return null
	if not held and _clock_now() - float(_last.get(sound, -INF)) < row.gap: return null
	var placed := at.is_finite()
	if not _room_for(placed, row.rank) or _free[placed].is_empty(): return null
	_last[sound] = _clock_now()
	var voice := Voice.new()
	voice.name = sound
	voice.rank = row.rank
	voice.held = held
	voice.db = row.db + db + random.randf_range(-row.spread.x, row.spread.x)
	voice.pitch = row.pitch * pitch * (1.0 + random.randf_range(-row.spread.y, row.spread.y))
	var stream := _stream(sound)
	voice.placed = placed
	voice.player = _free[placed].pop_back()
	if placed:
		voice.player.unit_size = row.near
		voice.player.max_distance = row.reach
		voice.player.global_position = at
	voice.player.stream = stream
	voice.player.bus = row.bus
	voice.player.pitch_scale = voice.pitch
	if held:
		voice.level = 0.0
		voice.seconds = row.loop
	_tell(voice)
	# two fires must not burn in step
	voice.player.play(random.randf() * stream.get_length() if held else 0.0)
	_voices.append(voice)
	started.emit(sound, placed)
	return voice

## Whether one more may start, pushing out the least important if that one matters less.
func _room_for(placed: bool, rank: int) -> bool:
	var heard := _voices.filter(func(v: Voice) -> bool: return v.placed == placed and v.target > 0.0)
	if heard.size() < _most[placed]: return true
	heard.sort_custom(func(a: Voice, b: Voice) -> bool: return a.rank < b.rank)
	if heard[0].rank >= rank: return false
	_let_go(heard[0], GIVE_WAY)
	return true

func _let_go(voice: Voice, seconds: float) -> void:
	voice.target = 0.0
	voice.seconds = seconds
	voice.held = false
	for key in _loops.keys():
		if _loops[key] == voice: _loops.erase(key)

func _process(_delta: float) -> void:
	# the engine's own delta is 0 while the game menu stops its clock (shell.gd)
	var now := Time.get_ticks_msec()
	var delta := clampf((now - _before) / 1000.0, 0.0, 0.1) if _before > 0 else 0.0
	_before = now
	for i in range(_voices.size() - 1, -1, -1):
		var voice := _voices[i]
		voice.level = move_toward(voice.level, voice.target, delta / maxf(voice.seconds, 0.01))
		voice.player.pitch_scale = move_toward(voice.player.pitch_scale, voice.pitch, BEND * delta)
		_tell(voice)
		if (voice.target > 0.0 or voice.level > 0.0) and voice.player.playing: continue
		# a loop that is held at nothing for the moment costs nothing and comes back by itself
		for key in _loops.keys():
			if _loops[key] == voice: _loops.erase(key)
		voice.player.stop()
		_free[voice.placed].append(voice.player)
		_voices.remove_at(i)

func _tell(voice: Voice) -> void:
	var db := SILENT if voice.level <= 0.0 else voice.db + linear_to_db(voice.level * voice.level)
	# Only a new level is handed over. The engine (4.8) puts a fresh record beside the old one each time and frees the old one two frames
	# later without asking whether its sound thread is still reading it: a needless write every frame ended the game now and then.
	if not is_equal_approx(voice.player.volume_db, db): voice.player.volume_db = db
	# nothing grows beyond its row by being close
	if voice.placed and not is_equal_approx(voice.player.max_db, db): voice.player.max_db = db

func _clock_now() -> float:
	return Time.get_ticks_msec() / 1000.0

## A variation, not the one of last time.
func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var all: Array[AudioStream] = []
		for path in Table.paths(sound):
			var stream: AudioStream = load(path)
			if Table.row(sound).has("loop"): _make_round(stream)
			all.append(stream)
		_streams[sound] = all
	var choice: Array = _streams[sound]
	var at := random.randi() % choice.size()
	if at == _last_file.get(sound, -1): at = (at + 1 + random.randi() % maxi(choice.size() - 1, 1)) % choice.size()
	_last_file[sound] = at
	return choice[at]

static func _make_round(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis: stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)

## Loads every sound once, so that none is read from the disk in the middle of play.
func warm_up() -> void:
	for sound in Table.ROWS:
		if not _streams.has(sound): _last_file[sound] = -1 if _stream(sound) == null else _last_file[sound]
