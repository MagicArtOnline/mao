extends RefCounted
## Where every sound goes on its way out, and how loud the player wants each part. Made in code, once for the whole game:
##
##   air ("Air") -> World ->\
##                   Magic ->  Master (one side only when asked for, then a limiter)
##               Interface ->/
##
## Air is the world as it comes through the air around the player: closed places ring in it, and a closer look at one thing (scripts/
## inspect.gd) takes it away. What is looked at goes past it, straight to World. No music yet: when there is some, it gets a row here.
const AIR := "Air"
const WORLD := "World"
const MAGIC := "Magic"
const INTERFACE := "Interface"
const MASTER := "Master"
const PARENTS := {WORLD: MASTER, AIR: WORLD, MAGIC: MASTER, INTERFACE: MASTER}
## No single place may be louder than this, whatever comes together (decibels, full scale).
const CEILING := -1.5
## Decibels the whole mix is raised by; the rows of sound_table.gd are set against each other, this against other games.
const LIFT := 4.0
## Hearing everything: the filter is open above what an ear can hear.
const OPEN_HZ := 20000.0
const GREY_HZ := 260.0
const GREY_DB := -38.0
const WATER_HZ := 420.0
## Milliseconds the end of the game waits for the sound thread at most.
const SETTLE_MOST := 250
enum {FILTER, ROOM}

static func ensure() -> void:
	if AudioServer.get_bus_index(WORLD) != -1: return
	for bus in PARENTS:
		AudioServer.add_bus()
		var at := AudioServer.bus_count - 1
		AudioServer.set_bus_name(at, bus)
		AudioServer.set_bus_send(at, PARENTS[bus])
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = OPEN_HZ
	filter.resonance = 0.4
	filter.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AIR), filter)
	var room := AudioEffectReverb.new()
	room.room_size = 0.62
	room.damping = 0.55
	room.hipass = 0.18
	room.predelay_msec = 28.0
	room.dry = 1.0
	room.wet = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AIR), room)
	var one_side := AudioEffectStereoEnhance.new()
	one_side.pan_pullout = 0.0
	AudioServer.add_bus_effect(0, one_side)
	AudioServer.set_bus_effect_enabled(0, 0, false)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING
	AudioServer.add_bus_effect(0, limiter)
	set_volume(MASTER, 1.0)

## How loud the player wants a part, 0 to 1. The ear hears steps of loudness, not of power, so the middle of the slider is about half as loud.
static func set_volume(bus: String, share: float) -> void:
	ensure()
	var at := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(at, share <= 0.0)
	AudioServer.set_bus_volume_db(at, linear_to_db(maxf(share, 0.001) ** 1.7) + (LIFT if bus == MASTER else 0.0))

## Both ears get the same, for whoever hears with one.
static func set_mono(on: bool) -> void:
	ensure()
	AudioServer.set_bus_effect_enabled(0, 0, on)

## How the air around the player carries sound: grey 0..1 (a closer look at one thing), under water 0..1, closed 0..1 (rock or walls near).
static func set_air(grey: float, under_water: float, closed: float) -> void:
	var at := AudioServer.get_bus_index(AIR)
	var open := OPEN_HZ * pow(GREY_HZ / OPEN_HZ, grey) * pow(WATER_HZ / OPEN_HZ, under_water)
	(AudioServer.get_bus_effect(at, FILTER) as AudioEffectLowPassFilter).cutoff_hz = clampf(open, 60.0, OPEN_HZ)
	(AudioServer.get_bus_effect(at, ROOM) as AudioEffectReverb).wet = 0.30 * closed * closed
	AudioServer.set_bus_volume_db(at, GREY_DB * grey)

## Waits until the sound thread has let go of what was just stopped; for the very end of the game. The thread takes a stopped sound out in
## its next round, and the engine does not wait for it: what it still holds then is reported as lost.
static func settle() -> void:
	var until := Time.get_ticks_msec() + SETTLE_MOST
	var rounds := 0
	var since := AudioServer.get_time_since_last_mix()
	while rounds < 2 and Time.get_ticks_msec() < until:
		OS.delay_msec(1)
		var now := AudioServer.get_time_since_last_mix()
		if now < since: rounds += 1
		since = now
