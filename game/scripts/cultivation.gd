extends RefCounted
## Mana reaching the player (DESIGN 3.8): a little always, more at rest, most while they sit and breathe. It counts whole ticks of world
## time for the model, decides nothing itself, and shows what happens: streams (look/fx/mana_flow.gd), the breath and the gauge (ui/).
##
## World time only: the lab steps it with its own physics step, so nothing runs while the tree is paused or the game is closed.
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Breath = preload("res://scripts/breath.gd")
const Controls = preload("res://scripts/controls.gd")
const Text = preload("res://scripts/workbench_text.gd")
const Model = preload("res://adapters/magic_model.gd")
const ManaFlow = preload("res://look/fx/mana_flow.gd")
## Seconds of world time in one tick of the core.
const TICK := 0.1
const TICKS_PER_SECOND := 10.0
## Standing still this long is rest.
const REST_AFTER := 1.5
const STILL_SPEED := 0.15
## Metres a seated player can be shoved before they are on their feet.
const SHOVED := 0.12
## Further than any shove in one step: the scene moved its origin under the player (scripts/open_land.gd), who sits where they sat.
const ORIGIN_MOVED := 1000.0
## Seconds to sit down or get up, and how far the eye sinks.
const SIT_SECONDS := 0.9
const EYE_DROP := 0.62
const STANDING_EYE := 0.55
## Below the eye and a little ahead of it, in metres: where the streams end when the player has no body to ask.
const CHEST := Vector3(0.0, -0.36, -0.22)
## The keys are named for this long, then the picture is left alone.
const HINT_SECONDS := 14.0
## Share of the store below which sitting down is suggested.
const LOW := 0.25

var lab
var breath := Breath.new()
var flow: ManaFlow
var seated := false
## 0 standing, 1 seated.
var seat := 0.0
## What the last tick saw, for the picture: {id, reach} and the posture.
var place := {"id": ManaPlaces.OPEN, "reach": 0}
var posture := Model.MOVING
var _clock := 0.0
var _still := 0.0
var _stood := Vector3.ZERO
var _since := 0.0
## Ids of the strong places where the player has sat, so the suggestion comes once.
var _known := {}

func _init(host) -> void:
	lab = host
	flow = ManaFlow.new(lab.fx)

## The key: sit down. Pressed again it is a breath, never a way up; walking is.
func sit() -> void:
	if seated: return
	if lab.mover.flying or not lab.player.is_on_floor():
		lab._report(Text.t("sit_on_ground"))
		return
	seated = true
	lab.unsaved = true
	_since = 0.0
	_stood = lab.player.global_position
	breath.begin(Controls.held(Controls.CULTIVATE))
	if lab.get("avatar") != null: lab.avatar.sit(true)

func stand() -> void:
	if not seated: return
	seated = false
	lab.unsaved = true
	if lab.get("avatar") != null: lab.avatar.sit(false)

## At once, for a load or a reset.
func drop() -> void:
	stand()
	seat = 0.0
	_clock = 0.0
	_still = 0.0
	flow.clear()
	_show(0.0)

func step(delta: float) -> void:
	if lab.player.global_position.distance_to(_stood) > ORIGIN_MOVED: _stood = lab.player.global_position
	if seated and _disturbed(): stand()
	var quiet: bool = lab.player.is_on_floor() and lab.player.velocity.length() < STILL_SPEED
	_still = _still + delta if quiet else 0.0
	posture = Model.FOCUSED if seated else (Model.RESTING if _still >= REST_AFTER else Model.MOVING)
	place = ManaPlaces.here(_spot()) if lab._at_lab() else {"id": ManaPlaces.OPEN, "reach": 0}
	if seated:
		_since += delta
		if place.reach > 0: _known[place.id] = true
		breath.step(delta, Controls.held(Controls.CULTIVATE))
	seat = move_toward(seat, 1.0 if seated else 0.0, delta / SIT_SECONDS)
	_clock += delta
	while _clock >= TICK - 0.0001:
		_clock -= TICK
		_tick()
	_show(delta)

func _tick() -> void:
	var got: Dictionary = lab.model.absorb(place.id, place.reach, posture, seated and breath.steady)
	if got.mana > 0 or got.grew: lab._update_hud()
	if got.grew:
		lab.unsaved = true
		lab.hud.gauge.grow()
		lab._report(Text.t("store_grew", [lab.model.capacity()]), "ok")

func _spot() -> Vector2:
	return Vector2(lab.player.global_position.x, lab.player.global_position.z)

func _disturbed() -> bool:
	return lab._wish() != Vector3.ZERO or lab.recoil.length() > 0.05 or lab.mover.flying or lab.player.global_position.distance_to(_stood) > SHOVED

## What the prompts say about sitting: how to breathe while seated, and sometimes that it is possible.
func prompts(others: Array) -> Array:
	if seated:
		if _since > HINT_SECONDS: return []
		return [{"key": Controls.label(Controls.CULTIVATE), "text": Text.t("prompt_breathe")}, {"key": Controls.label(Controls.MOVE_FORWARD), "text": Text.t("prompt_stand")}]
	if not others.is_empty() or posture != Model.RESTING: return others
	var low: bool = lab.model.mana < lab.model.capacity() * LOW
	var new_place: bool = place.reach > 50 and not _known.has(place.id)
	return [{"key": Controls.label(Controls.CULTIVATE), "text": Text.t("prompt_sit")}] if low or new_place else others

func _show(delta: float) -> void:
	var calm := smoothstep(0.0, 1.0, seat)
	var level: float = breath.level * calm
	lab.camera.position.y = STANDING_EYE - EYE_DROP * calm
	lab.fx.feel.calm = calm
	lab.fx.feel.breath = level
	if lab.get("avatar") != null: lab.avatar.breath = breath.level if seated else -1.0
	var rate: float = lab.model.flow(place.id, place.reach, posture) * TICKS_PER_SECOND
	var full: bool = lab.model.mana >= lab.model.capacity()
	lab.hud.gauge.set_flow(0.0 if full else rate, lab.model.remainder())
	lab.hud.show_breath(calm, level, lab.model.calm(), breath.steady)
	if delta <= 0.0: return
	var pull := ManaPlaces.pull(_spot()) if lab._at_lab() else {"at": _spot(), "share": 0.0}
	lab.strong_places.draw_on(place.id, calm * place.reach / 100.0 * (0.4 + 0.6 * level))
	flow.advance(delta, {"chest": _chest(), "ground": lab.player.global_position.y - 0.95, "ahead": -lab.player.global_basis.z, "calm": calm, "breath": level, "inhaling": breath.inhaling,
		"rate": rate, "full": full, "reach": place.reach / 100.0, "pull": pull.share, "toward": Vector3(pull.at.x, lab.player.global_position.y, pull.at.y)})

func _chest() -> Vector3:
	if lab.get("avatar") != null: return lab.avatar.chest()
	return lab.camera.global_position + lab.player.global_basis * CHEST
