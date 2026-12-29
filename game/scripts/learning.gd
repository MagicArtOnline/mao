extends RefCounted
## What the character learns from (DESIGN 3.10): watches what has happened in play, tells the core, and shows what it gave. It decides no
## number. Refused casts never get here, and nothing is learned from a menu.
const Text = preload("res://scripts/workbench_text.gd")
const Findings = preload("res://scripts/findings.gd")
## Seconds a land has to hold before it is counted as entered, so a walk along a border does not count.
const ENTER_SECONDS := 2.0
## A strong place is found when this much of it is felt, in percent.
const FOUND_REACH := 60
## Where nothing else is named: the lab itself.
const HOME := "station"

var lab
## Only a game that is being played teaches (shell/shell.gd sets this). A world started alone, for a test or a measurement, stays as it was
## set up: what it learned would carry the day's date, and two equal runs would no longer be equal.
var awake := false
var _land := ""
var _since := 0.0
var _was_calm := false
var _places := {}

func _init(host) -> void:
	lab = host

## The committed events of a cast or a look (scripts/spell_events.gd).
func watch(events: Array) -> void:
	for event in events:
		if event.kind == "read" and event.status == "known": did("read", event.material)
		if event.status != "applied": continue
		did(event.kind, event.material)
		if event.band == "hot": did("hot", event.material)

func step(delta: float) -> void:
	var land: String = lab.land_here()
	_since = _since + delta if land == _land else 0.0
	_land = land
	if land != "" and _since >= ENTER_SECONDS and _since - delta < ENTER_SECONDS: did("land", land)
	var place: Dictionary = lab.cultivation.place
	if place.reach >= FOUND_REACH and not _places.has(place.id):
		_places[place.id] = true
		did("place", place.id)
	var calm: bool = lab.model.calm() >= 1.0
	if calm and not _was_calm: did("calm", place.id)
	_was_calm = calm

func did(kind: String, subject: String) -> void:
	if not awake: return
	var got: Dictionary = lab.model.learn(kind, subject, int(Time.get_unix_time_from_system()), _land if _land != "" else HOME)
	if got.experience == 0: return
	lab.unsaved = true
	if got.first: lab.hud.discovered(Findings.icon(kind), Findings.caption(kind), Findings.title(kind, subject), got.experience, kind in Findings.GREAT)
	lab.hud.level.set_growth(lab.model.growth())
	if got.levels == 0: return
	lab._update_hud()
	lab.hud.level_reached(lab.model.growth().level, lab.model.capacity())

## The level as it is, without a word: at the start, after a load and after a reset.
func show_level() -> void:
	_places.clear()
	_was_calm = false
	lab.hud.forget_news()
	lab.hud.level.show_at_once(lab.model.growth())
