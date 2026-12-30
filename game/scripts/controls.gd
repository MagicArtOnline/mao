extends RefCounted
## The one table of what the player can press. Every key the lab, the world and the spell workbench react to is an
## InputMap action named here; nothing else in game/scripts mentions a KEY_* constant. To rebind a key, edit its row in
## BINDINGS (or define an action of the same name in project.godot: a name that is already in the InputMap is left
## alone, so the project setting wins). The player changes keys on the Controls page; shell/settings_book.gd keeps them.
##
## Keys are PHYSICAL keys (the key's place on the keyboard, not the letter it prints), so WASD stays WASD on other
## layouts. That also means "Ctrl+Z" is the key in Z's place. Rows with "ctrl"/"shift" are matched exactly: Ctrl+Z is
## undo, Ctrl+Shift+Z is the second redo binding and never undo.
##
## "scope" says where an action is read: lab (the walking lab, ignored while the workbench is open), world (only the
## terrain-lab scene), workbench (only while the overlay is open), screen (only while the game screen, game/screens/, is open), shell (always, menus included). It is documentation for PLAY.md, and it
## says which keys the player may change (can_rebind).
const MOVE_FORWARD := "mao_move_forward"
const MOVE_BACK := "mao_move_back"
const MOVE_LEFT := "mao_move_left"
const MOVE_RIGHT := "mao_move_right"
const RUN := "mao_run"
const JUMP := "mao_jump"
const FLY_DOWN := "mao_fly_down"
const CULTIVATE := "mao_cultivate"
const TOGGLE_FLY := "mao_toggle_fly"
const RECIPE_HEAT := "mao_recipe_heat"
const RECIPE_PUSH := "mao_recipe_push"
const RECIPE_BOTH := "mao_recipe_both"
const TOGGLE_HEAT := "mao_toggle_heat"
const TOGGLE_PUSH := "mao_toggle_push"
const TOOL_CUT := "mao_tool_cut"
const TOOL_FILL := "mao_tool_fill"
const SAVE := "mao_save"
const LOAD := "mao_load"
const RESET := "mao_reset"
const TOGGLE_VIEW := "mao_toggle_view"
const SWAP_SHOULDER := "mao_swap_shoulder"
const RELEASE_CURSOR := "mao_release_cursor"
const HELP := "mao_help"
const DEBUG := "mao_debug"
const TIME_OF_DAY := "mao_time_of_day"
const REDUCE_FLASHES := "mao_reduce_flashes"
const WORKBENCH_OPEN := "mao_workbench_open"
const WORKBENCH_CLOSE := "mao_workbench_close"
const WORKBENCH_UNDO := "mao_workbench_undo"
const WORKBENCH_REDO := "mao_workbench_redo"
const WORKBENCH_REDO_ALT := "mao_workbench_redo_alt"
const WORKBENCH_CAST := "mao_workbench_cast"
const WORKBENCH_CAST_PAD := "mao_workbench_cast_pad"
const FULLSCREEN := "mao_fullscreen"
const GATHER := "mao_gather"
const QUICK_1 := "mao_quick_1"
const QUICK_2 := "mao_quick_2"
const TOOL_WHEEL := "mao_tool_wheel"
const SCREEN_BAG := "mao_screen_bag"
const SCREEN_CHARACTER := "mao_screen_character"
const SCREEN_SPELLS := "mao_screen_spells"
const SCREEN_PREVIOUS := "mao_screen_previous"
const SCREEN_NEXT := "mao_screen_next"

## action -> {scope, what, keys: [{key, ctrl?, shift?, alt?}]}. Order is the order PLAY.md lists them in.
const BINDINGS := {
	MOVE_FORWARD: {"scope": "lab", "what": "Move forward", "keys": [{"key": KEY_W}]},
	MOVE_BACK: {"scope": "lab", "what": "Move back", "keys": [{"key": KEY_S}]},
	MOVE_LEFT: {"scope": "lab", "what": "Move left", "keys": [{"key": KEY_A}]},
	MOVE_RIGHT: {"scope": "lab", "what": "Move right", "keys": [{"key": KEY_D}]},
	RUN: {"scope": "lab", "what": "Run (hold); faster flight", "keys": [{"key": KEY_SHIFT}]},
	JUMP: {"scope": "lab", "what": "Jump; rise while flying", "keys": [{"key": KEY_SPACE}]},
	FLY_DOWN: {"scope": "lab", "what": "Sink while flying", "keys": [{"key": KEY_CTRL}]},
	TOGGLE_FLY: {"scope": "lab", "what": "Lab flight on or off (a lab tool, not a spell)", "keys": [{"key": KEY_F}]},
	GATHER: {"scope": "lab", "what": "Take what lies or grows in front of you", "keys": [{"key": KEY_G}]},
	TOOL_WHEEL: {"scope": "lab", "what": "Hold: choose the tool in the hand with the mouse. Short press: the one before", "keys": [{"key": KEY_Z}]},
	QUICK_1: {"scope": "lab", "what": "Throw or use what is in the first quick slot", "keys": [{"key": KEY_6}]},
	QUICK_2: {"scope": "lab", "what": "The same for the second", "keys": [{"key": KEY_7}]},
	CULTIVATE: {"scope": "lab", "what": "Sit down and draw in mana; then hold it to breathe in, or just sit", "keys": [{"key": KEY_C}]},
	RECIPE_HEAT: {"scope": "lab", "what": "Select heat", "keys": [{"key": KEY_1}]},
	RECIPE_PUSH: {"scope": "lab", "what": "Select push", "keys": [{"key": KEY_2}]},
	RECIPE_BOTH: {"scope": "lab", "what": "Select heat then push", "keys": [{"key": KEY_3}]},
	TOGGLE_HEAT: {"scope": "world", "what": "Toggle heat in the recipe", "keys": [{"key": KEY_Q}]},
	TOGGLE_PUSH: {"scope": "world", "what": "Toggle push in the recipe", "keys": [{"key": KEY_E}]},
	TOOL_CUT: {"scope": "world", "what": "Take the spade in the hand, to dig", "keys": [{"key": KEY_4}]},
	TOOL_FILL: {"scope": "world", "what": "Take the spade in the hand, to put earth back", "keys": [{"key": KEY_5}]},
	SAVE: {"scope": "lab", "what": "Save the world", "keys": [{"key": KEY_F5}]},
	LOAD: {"scope": "lab", "what": "Load the saved world", "keys": [{"key": KEY_F9}]},
	RESET: {"scope": "lab", "what": "Reset the world (the save is kept)", "keys": [{"key": KEY_R}]},
	TOGGLE_VIEW: {"scope": "lab", "what": "First or third person", "keys": [{"key": KEY_V, "shift": true}]},
	SWAP_SHOULDER: {"scope": "lab", "what": "Third person: look over the other shoulder", "keys": [{"key": KEY_X}]},
	RELEASE_CURSOR: {"scope": "lab", "what": "Close what is open, else the game menu", "keys": [{"key": KEY_ESCAPE}]},
	HELP: {"scope": "lab", "what": "Show or hide the controls page", "keys": [{"key": KEY_F1}]},
	DEBUG: {"scope": "lab", "what": "Show or hide the debug overlay", "keys": [{"key": KEY_F3}]},
	TIME_OF_DAY: {"scope": "lab", "what": "Change the time of day (visual only)", "keys": [{"key": KEY_T}]},
	REDUCE_FLASHES: {"scope": "lab", "what": "Calmer spell effects (reduce flashes) on or off", "keys": [{"key": KEY_F4}]},
	WORKBENCH_OPEN: {"scope": "lab", "what": "Open the spell workbench", "keys": [{"key": KEY_TAB}]},
	SCREEN_CHARACTER: {"scope": "lab", "what": "Open the game screen at Character; again to close it", "keys": [{"key": KEY_I}]},
	SCREEN_BAG: {"scope": "lab", "what": "Open the game screen at the bag; again to close it", "keys": [{"key": KEY_B}]},
	SCREEN_SPELLS: {"scope": "lab", "what": "Open the game screen at Spells; again to close it", "keys": [{"key": KEY_K}]},
	SCREEN_PREVIOUS: {"scope": "screen", "what": "Game screen: the section to the left (gamepad: left shoulder)", "keys": [{"key": KEY_Q}]},
	SCREEN_NEXT: {"scope": "screen", "what": "Game screen: the section to the right (gamepad: right shoulder)", "keys": [{"key": KEY_E}]},
	WORKBENCH_CLOSE: {"scope": "workbench", "what": "Close the workbench", "keys": [{"key": KEY_ESCAPE}]},
	WORKBENCH_UNDO: {"scope": "workbench", "what": "Undo a structural edit", "keys": [{"key": KEY_Z, "ctrl": true}]},
	WORKBENCH_REDO: {"scope": "workbench", "what": "Redo", "keys": [{"key": KEY_Y, "ctrl": true}]},
	WORKBENCH_REDO_ALT: {"scope": "workbench", "what": "Redo (second binding)", "keys": [{"key": KEY_Z, "ctrl": true, "shift": true}]},
	WORKBENCH_CAST: {"scope": "workbench", "what": "Cast the open graph", "keys": [{"key": KEY_ENTER, "ctrl": true}]},
	WORKBENCH_CAST_PAD: {"scope": "workbench", "what": "Cast (keypad Enter)", "keys": [{"key": KEY_KP_ENTER, "ctrl": true}]},
	FULLSCREEN: {"scope": "shell", "what": "Full screen or window", "keys": [{"key": KEY_F11}, {"key": KEY_ENTER, "alt": true}]},
}

## Scopes whose modifiers must match exactly. In the world they need not, because Shift and Ctrl are held to run and sink.
const EXACT_SCOPES := ["workbench", "shell"]
## Actions of the lab the player cannot move: Esc always leads out.
const FIXED := [RELEASE_CURSOR]
## Keys no action may be moved to: they belong to the system or to the menus.
const RESERVED_KEYS := [KEY_ESCAPE, KEY_F11, KEY_META, KEY_ALT, KEY_PRINT, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK]
const MODIFIER_KEYS := [KEY_SHIFT, KEY_CTRL]

## Pairs that share a key on purpose because they are read in different places (Esc releases the cursor in the lab
## and closes the overlay; the lab ignores everything while the overlay is open).
const SHARED_KEYS := [[RELEASE_CURSOR, WORKBENCH_CLOSE], [TOGGLE_HEAT, SCREEN_PREVIOUS], [TOGGLE_PUSH, SCREEN_NEXT]]

## Names shorter than the engine's, for key caps.
const SHORT_NAMES := {"Escape": "Esc"}

## Register every action that the InputMap does not have yet. Safe to call any number of times.
static func install() -> void:
	for action in BINDINGS:
		if InputMap.has_action(action): continue
		InputMap.add_action(action)
		for row in BINDINGS[action].keys:
			InputMap.action_add_event(action, _key_event(row))

static func _key_event(row: Dictionary) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = row.key
	ev.ctrl_pressed = row.get("ctrl", false)
	ev.shift_pressed = row.get("shift", false)
	ev.alt_pressed = row.get("alt", false)
	ev.pressed = true
	return ev

## True when event is a fresh press (not a key repeat) of the action. Works for real key events and for
## InputEventAction, so a test can drive an action without naming a key. EXACT_SCOPES says where modifiers must match exactly.
## Elsewhere a key's own modifiers are needed and further ones ignored: Shift+V also works while Shift is held to run, V alone does nothing.
static func pressed(event: InputEvent, action: String) -> bool:
	if not (event is InputEventKey or event is InputEventAction): return false
	if not event.is_pressed() or event.is_echo(): return false
	install()
	return event.is_action(action, BINDINGS.get(action, {}).get("scope") in EXACT_SCOPES)

## Is the action held right now (movement).
static func held(action: String) -> bool:
	install()
	return Input.is_action_pressed(action)

## Forgets what is held, so that a key pressed in a menu does nothing in the world behind it. It counts again from its next press.
static func let_go() -> void:
	for action in BINDINGS:
		if InputMap.has_action(action): Input.action_release(action)

# ------------------------------------------------------------------ the player's own keys

static func can_rebind(action: String) -> bool:
	return BINDINGS.has(action) and BINDINGS[action].scope in ["lab", "world"] and not action in FIXED

## The key an action has now, as a row of the table: {key, ctrl?, shift?}.
static func binding(action: String) -> Dictionary:
	install()
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey: return row_of(ev)
	return {}

static func row_of(event: InputEventKey) -> Dictionary:
	var row := {"key": event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode}
	if event.ctrl_pressed and row.key != KEY_CTRL: row.ctrl = true
	if event.shift_pressed and row.key != KEY_SHIFT: row.shift = true
	return row

static func allowed(row: Dictionary) -> bool:
	return row.get("key") is int and row.key > 0 and not row.key in RESERVED_KEYS

## The other lab or world action on the same key, "" when it is free. Modifiers do not make a key free: the world ignores further ones.
static func taken_by(row: Dictionary, action: String) -> String:
	for other in BINDINGS:
		if other != action and can_rebind(other) and binding(other).get("key") == row.key: return other
	return ""

## Gives an action another key. An action that had it takes the old one in exchange, so nothing is ever without a key. Returns the
## action that was moved, or "".
static func rebind(action: String, row: Dictionary) -> String:
	if not can_rebind(action) or not allowed(row): return ""
	var other := taken_by(row, action)
	if other != "": _bind(other, binding(action))
	_bind(action, row)
	return other

## Actions whose key is not the table's: {action: row}. This is what is stored.
static func changed() -> Dictionary:
	var out := {}
	for action in BINDINGS:
		if can_rebind(action) and binding(action) != BINDINGS[action].keys[0]: out[action] = binding(action)
	return out

static func reset_keys() -> void:
	install()
	for action in BINDINGS:
		if can_rebind(action): _bind(action, BINDINGS[action].keys[0])

## Takes over stored keys. Rows that make no sense are left out; if two actions end up on one key, all keys go back to the table's.
static func restore(stored: Dictionary) -> void:
	if stored.is_empty(): return
	reset_keys()
	for action in stored:
		if action is String and can_rebind(action) and stored[action] is Dictionary and allowed(stored[action]): _bind(action, stored[action])
	for action in BINDINGS:
		if can_rebind(action) and taken_by(binding(action), action) != "": return reset_keys()

static func _bind(action: String, row: Dictionary) -> void:
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, _key_event(row))

## An InputEventAction press, for tests and for any caller that has an action rather than a key.
static func action_event(action: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev

## The first key event the action is bound to, as the keyboard would send it (used to prove the table reaches the
## InputMap and the matching, not to drive tests).
static func key_event_for(action: String) -> InputEventKey:
	return _key_event(BINDINGS[action].keys[0])

## "Ctrl+Shift+Z" style label of the key an action is bound to now (the player's own, project.godot's, or the table's).
static func label(action: String) -> String:
	install()
	var bound: Array = InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool: return e is InputEventKey)
	return _key_name(bound[0] if not bound.is_empty() else key_event_for(action))

static func _key_name(ev: InputEventKey) -> String:
	var parts := PackedStringArray()
	if ev.ctrl_pressed: parts.append("Ctrl")
	if ev.shift_pressed: parts.append("Shift")
	if ev.alt_pressed: parts.append("Alt")
	var key := OS.get_keycode_string(ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode)
	parts.append(SHORT_NAMES.get(key, key))
	return "+".join(parts)
