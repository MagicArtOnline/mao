extends RefCounted
## The game's window: its mode, where it was, and how large the interface is drawn in it. The picture always fills the window; the
## interface is laid out in units of which at least a given number fit, so nothing is ever cut off, whatever the size, shape or scale.
const TITLE := "MAO - Magic Art Online"
const SMALLEST := Vector2i(960, 540)
## The layout the interface was drawn for; a window of this size shows it one to one.
const DESIGN := Vector2(1280, 720)
## Units every menu and the HUD fit into.
const ROOM := Vector2(800, 450)
## Below this many pixels a unit, text gets hard to read, so a small window shows a tighter layout and not smaller letters.
const READABLE := 1.0
## How much of the screen a first window takes.
const FIRST_SHARE := 0.8
## The title bar lies above the place the engine reports. Less of it than GRAB on the screen, and the window could not be moved again.
const TITLE_BAR := 32
const GRAB := Vector2i(160, 16)
const MODES := {"windowed": Window.MODE_WINDOWED, "borderless": Window.MODE_FULLSCREEN, "fullscreen": Window.MODE_EXCLUSIVE_FULLSCREEN}

var window: Window
## Where the window is when it is a window: {size, position, screen, maximized}. Kept in the settings file.
var place: Dictionary
## Controls that need more than ROOM while they are visible (the workbench, the controls page): their size is a Callable -> Vector2.
var guests := {}
var _ui_scale := 1.0
var _mode := ""

func _init(root: Window, kept: Dictionary) -> void:
	window = root
	place = kept
	window.title = TITLE
	window.min_size = SMALLEST
	window.size_changed.connect(fit)

# ------------------------------------------------------------------ mode and place

func set_mode(mode: String) -> void:
	if DisplayServer.get_name() == "headless" or mode == _mode: return
	if _mode == "windowed": remember()
	var first := _mode == ""
	_mode = mode
	var screens := _screens()
	var spot := recover(place, screens, DisplayServer.get_primary_screen())
	if mode != "windowed":
		if first: window.current_screen = spot.screen
		window.mode = MODES[mode]
		return
	window.mode = Window.MODE_WINDOWED
	window.current_screen = spot.screen
	window.size = spot.size
	window.position = spot.position
	if spot.maximized: window.mode = Window.MODE_MAXIMIZED

## Notes where the window is, if it is one. There is no signal for a moved window, so this is asked before the place matters.
func remember() -> void:
	if DisplayServer.get_name() == "headless" or not window.mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED]: return
	place.screen = window.current_screen
	place.maximized = window.mode == Window.MODE_MAXIMIZED
	if place.maximized: return
	place.size = window.size
	place.position = window.position

static func _screens() -> Array:
	return range(DisplayServer.get_screen_count()).map(func(i: int) -> Rect2i: return DisplayServer.screen_get_usable_rect(i))

## The place to really use: the kept one as far as today's screens allow, else the middle of a screen that is there. screens: their usable areas.
static func recover(kept: Dictionary, screens: Array, primary: int) -> Dictionary:
	var asked: Variant = kept.get("screen")
	var there: bool = asked is int and asked >= 0 and asked < screens.size()
	var screen: int = asked if there else clampi(primary, 0, screens.size() - 1)
	var whole: Rect2i = screens[screen]
	var area := whole.grow_side(SIDE_TOP, -TITLE_BAR)
	var size := Vector2i(Vector2(area.size) * FIRST_SHARE)
	if kept.get("size") is Vector2i: size = kept.size
	size = size.clamp(SMALLEST.min(area.size), area.size)
	var middle := area.position + (area.size - size) / 2
	var position: Vector2i = kept.position if there and kept.get("position") is Vector2i else middle
	var grip := Rect2i(position - Vector2i(0, TITLE_BAR), Vector2i(size.x, TITLE_BAR)).intersection(whole)
	if grip.size.x < GRAB.x or grip.size.y < GRAB.y: position = middle
	return {"screen": screen, "size": size, "position": position, "maximized": kept.get("maximized") == true}

# ------------------------------------------------------------------ the size of the interface

func set_ui_scale(scale: float) -> void:
	_ui_scale = scale
	fit()

func fit() -> void:
	var room := ROOM
	for guest: Control in guests:
		if is_instance_valid(guest) and guest.is_visible_in_tree(): room = room.max(guests[guest].call())
	window.content_scale_factor = factor(Vector2(window.size), _ui_scale, room)

## What the engine's own scale (the window against DESIGN) has to be multiplied with.
static func factor(size: Vector2, ui_scale: float, room: Vector2) -> float:
	var engine := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var wanted := maxf(engine, READABLE) * ui_scale
	return maxf(minf(wanted, minf(size.x / room.x, size.y / room.y)), 0.1) / engine
