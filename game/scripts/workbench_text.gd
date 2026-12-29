extends RefCounted
## Every string the spell workbench, the HUD and the lab show, in one place, so a later localisation touches only this file.
## English only for now. t("key", [args]) formats with % when args are given.
##
## Refusals and validation failures are CODES, not sentences. A code is a stable machine name: the core's reason names
## keep the core's PascalCase ("MissingInput", "TooManyRepeats"), the cast statuses keep the core's CastStatus names
## ("OutOfContact"), and everything the adapter or the lab adds is lower snake_case ("busy", "save_version_unsupported",
## "outside_site"). The one table REASONS maps code -> English; reason(code) looks it up and an unknown code is shown as
## "Refused (code X)" so it is visible and searchable instead of blank. Tests assert codes; text is for people.
const S := {
	"undo": "Undo", "redo": "Redo", "new": "New", "save": "Save", "load": "Load", "close": "Close",
	"example_load": "Open example", "example_heat-after-wait": "Heat after a wait", "example_keep-warm": "Keep it warm",
	"remove": "Remove",
	"none": "not set", "none_optional": "optional",
	"target": "Target", "cast": "Cast", "step": "Step one beat", "auto_beat": "Auto beats", "auto_beat_hint": "Run the beats of a cast spell by themselves",
	"key_next": "Next field", "key_close": "Back to the lab",
	"validation_ok": "Graph is valid.",
	"validation_bad": "Not ready. %s",
	"lab_saved": "Saved committed lab state.", "lab_loaded": "Loaded saved state.",
	"lab_reset": "Lab reset (existing save retained).",
	"lab_load_refused": "Invalid or incompatible save (%s); state unchanged.",
	"world_saved": "World saved: mana, magic state, terrain, material.",
	"world_loaded": "World loaded. Player returned to the lab.",
	"world_load_refused": "Invalid world save (%s); live state unchanged.",
	"refused_plain": "%s: %s",
	"action_heat": "Heat", "action_push": "Push", "action_both": "Heat + Push", "action_cut": "Dig", "action_fill": "Fill",
	"action_done": "%s applied (-%d mana)",
	"in_reach": "in reach", "out_of_reach": "out of reach, move closer",
	"band_cool": "cool", "band_warm": "warm", "band_hot": "hot",
	"read_out_of_reach": "%s: move closer to read",
	"prompt_sit": "Sit and breathe", "prompt_breathe": "Hold as you breathe in, or just sit", "prompt_stand": "Stand up", "sit_on_ground": "You can only sit down on the ground.",
	"store_grew": "You can hold a little more mana: %d", "help_cultivate": "Sit and draw in mana", "prompt_look": "Click to look around", "prompt_cast": "Cast %s", "prompt_read": "Look closely", "prompt_read_end": "Look away", "prompt_approach": "Approach an exposed terrain face",
	"material_stone": "stone", "material_wood": "wood", "material_metal": "metal", "material_clay": "clay", "material_cloth": "cloth",
	"inspect_material": "Made of", "inspect_warmth": "WARMTH", "inspect_sensed": "Sensed by", "inspect_by_touch": "touch", "inspect_when": "When",
	"inspect_now": "just now (beat %d)", "inspect_ago": "%d s ago (beat %d)", "inspect_not_felt": "Unknown",
	"inspect_unknown": "NOT KNOWN", "inspect_how_warm": "how warm it is", "inspect_exact": "exact warmth", "inspect_inside": "what is inside", "inspect_weight": "weight",
	"workbench": "Spell workbench",
	"debug_title": "DEBUG (%s hides)",
	"help_title": "Controls", "help_close": "or Esc closes this page",
	"help_group_move": "MOVE AND ACT", "help_group_actions": "ACTION SLOTS", "help_group_lab": "LAB", "help_group_pages": "PAGES",
	"help_mouse": "mouse", "help_move": "Walk", "help_run": "Run (hold)", "help_jump": "Jump, or rise in flight", "help_fly": "Lab flight on / off", "help_fly_down": "Sink in flight",
	"fly_on": "Lab flight: on", "fly_off": "Lab flight: off", "help_look": "Look around", "help_cast": "Use the selected action", "help_read": "Look closely and feel how warm it is",
	"help_cursor": "Free the mouse cursor", "help_save": "Save", "help_load": "Load the save", "help_reset": "Reset (the save is kept)",
	"help_toggle": "Add or drop heat / push", "help_cut": "Dig a block", "help_fill": "Fill a block", "help_debug": "Debug overlay", "help_reduce_flashes": "Reduce flashes", "help_time": "Time of day (looks only)",
	"time_of_day_dusk": "Dusk", "time_of_day_morning": "Clear morning", "time_of_day_": "This look has one time of day",
	"reduce_flashes_on": "Reduce flashes: on", "reduce_flashes_off": "Reduce flashes: off",
	"help_note": "Dig and Fill are temporary lab tools, not starter spells.",
	"trace_title": "Trace", "trace_beat": "BEAT %d",
	"trace_empty": "No cast yet.",
	"cast_accepted": "Cast accepted (instance %d) at beat %d.",
	"cast_refused": "Cast refused: %s. Nothing was debited.",
	"busy": "A spell is still running; step or wait until it finishes.",
	"finished": "Spell finished at beat %d.",
	# One trace line is "beat N  <step id> <body>"; the timeline shows the same body under a heading for the beat.
	"trace_line": "beat %d  %s %s",
	"row_ok": "%s: applied, cost %d%s",
	"row_refused": "%s: refused (%s)%s",
	"read_line": "read %s: %s %d..%d",
	"read_unnamed": "read %s %d..%d",
	"read_absent": "read %s: nothing to read",
	"read_typed": "read %s by %s: %s %d..%d (sampled at beat %d, valid for %d beats)",
	"read_typed_unknown": "read %s by %s: unknown, %s (sampled at beat %d)",
	"decision": "decided %s",
	"safe_trace_title": "Safe view", "safe_trace_hint": "What the core lets a viewer see: every request, result, observation and decision",
	"entry_line": "beat %d  instance %d  #%d  %s %s %s  %s",
	"order_label": "served %d of %d", "order_hint": "Order in which steps are served when mana is short (%s)",
	"order_up": "Earlier", "order_down": "Later",
	"order_moved": "Order changed: %s is now served at place %d.",
	"saved": "Saved the graph to %s.",
	"save_failed": "Could not save the graph.",
	"no_save": "No saved graph.",
	"bad_file": "Not a workbench file (%s); the graph is unchanged.",
	"loaded": "Loaded the saved graph.",
	"load_refused": "Load refused: %s. The graph is unchanged.",
	"example_loaded": "Loaded example %s.",
	"param_refused": "Refused: %s",
	"restored_running": "Loaded: spell instance %d on %s resumes at beat %d.",
	"restored_idle": "Loaded: no spell was running.",
	"restored_dormant": "Loaded: %d saved spell(s) cannot run in this build and stay dormant (%s).",
	"state_refused": "Load refused: %s. The previous state, including a running spell, is unchanged.",
	# spell steps, their ports, settings and choices (ui/step_book.gd); a missing row shows the core's own name
	"category_flow": "FLOW", "category_observe": "SENSE AND COMPARE", "category_act": "ACT", "category_memory": "MEMORY",
	"palette_hint": "Add a step (%s)",
	"step_start@1": "Start", "step_when@1": "When", "step_wait@1": "Wait", "step_wait@2": "Wait and repeat",
	"step_find@1": "Find", "step_read@1": "Read", "step_read@2": "Read in detail", "step_const@1": "Fixed value", "step_compare@1": "Compare",
	"step_heat@1": "Heat", "step_push@1": "Push", "step_channel@1": "Mana channel", "step_anchor@1": "Anchor",
	"step_remember@2": "Remember", "step_recall@1": "Recall", "step_recall@2": "Recall in detail",
	"port_in": "after", "port_out": "next", "port_done": "done", "port_yes": "yes", "port_no": "no", "port_unknown": "unknown",
	"port_target": "target", "port_obs": "reading", "port_cond": "if", "port_result": "result", "port_lhs": "this", "port_rhs": "that",
	"port_route": "fed by", "port_anchor": "anchor", "port_value": "value",
	"param_beats": "beats", "param_repeat": "times", "param_type": "kind", "param_value": "value", "param_id": "what", "param_property": "what",
	"param_op": "is this", "param_cell": "cell", "param_source": "source", "param_empty": "spell target",
	"choice_lt": "below that", "choice_le": "at most that", "choice_gt": "above that", "choice_ge": "at least that",
}

## code -> English. Add a row here for every code a refusal can carry; tests/test_codes.gd fails when a known code has no row.
const REASONS := {
	# MAO.Core GraphReason (graph validation and editing)
	"UnknownSchema": "This is not a graph this build understands (unknown schema)",
	"Malformed": "The graph is malformed",
	"TooManyNodes": "The graph has too many nodes",
	"TooManyEdges": "The graph has too many connections",
	"BadNodeId": "A node has an invalid id",
	"DuplicateNodeId": "Two nodes share an id",
	"UnknownNodeKind": "A node has a kind this build does not know",
	"UnknownNodeVersion": "A node uses a version this build cannot run",
	"ReservedNodeKind": "A node uses a kind that is reserved",
	"BadParam": "A node setting is not allowed",
	"StartCount": "A graph needs exactly one starting point",
	"DanglingEdge": "A connection points at something that does not exist",
	"UnknownPort": "A connection uses a port that does not exist",
	"MultipleInputs": "An input has more than one source",
	"TypeMismatch": "The output type does not fit that input",
	"MissingInput": "A required input is not connected",
	"Cycle": "The graph loops back on itself",
	"TooDeep": "The graph is nested too deeply",
	"TooManyRepeats": "A repeat is above the allowed limit",
	"TooManyCells": "The graph remembers in too many cells",
	"TooManyParams": "A node has too many settings",
	"TextTooLong": "A text value is too long",
	"BadOrder": "The order of the spell's actions is not valid",
	# MAO.Core CastStatus (a cast, or one row of it, refused)
	"InvalidRecipe": "The recipe is not valid",
	"UnknownAction": "Unknown action",
	"NoTarget": "No target",
	"OutOfContact": "Out of contact",
	"InvalidMovementOrReaction": "No valid movement or reaction",
	"ThermalLimit": "Thermal limit reached",
	"InsufficientMana": "Not enough mana",
	"CounterLimit": "Cast counter limit reached",
	"GraphInvalid": "The graph is not valid",
	"TooManyInstances": "Too many spells are running",
	"MemoryConflict": "Two writers use one memory cell",
	"ZoneNotAccessible": "That part cannot be reached by contact",
	# adapter and lab codes
	"busy": "A spell is still running",
	"out_of_contact": "Out of contact",
	"placement_blocked": "Placement blocked by the player",
	"no_retained_material": "No retained material",
	"insufficient_mana": "Not enough mana",
	"debit_rejected": "Debit rejected; the edit was reverted",
	"no_terrain": "No terrain within reach",
	"outside_site": "Outside the site",
	"foundation_locked": "The foundation is locked",
	"no_change": "No change",
	"unknown_status": "Not done",
	"save_version_unsupported": "Save version not supported by this build",
	"save_malformed": "Not a valid save",
	"save_v1_running_spell": "A version 1 save cannot carry a running spell",
	"magic_state_refused": "The magic state is inconsistent or unsupported",
	"lab_state_invalid": "The saved lab state is invalid",
	"terrain_refused": "The saved terrain was refused",
	"material_mismatch": "Retained material does not match the terrain edits",
	"run_record_missing": "Run record missing",
	"run_record_bad": "Run record has a bad direction",
	"not_a_save": "Not a save",
	"save_open_failed": "Could not open the save file",
	"save_write_failed": "The save could not be written",
	"no_valid_save": "No valid save",
}
## Shown for a code that is not in REASONS: visible, carries the code, never blank.
const UNKNOWN_REASON := "Refused (code %s)"

## The English for a code, with an optional "at <place>" (a node or edge id from the core) and detail appended.
static func reason(code: String, where: String = "") -> String:
	var text: String = REASONS.get(code, UNKNOWN_REASON % code)
	if where != "": text += " at " + where
	return text

## Like reason(), with a detail in brackets (a value, not a place): "Save version not supported by this build (3)".
static func reason_with(code: String, detail: String = "") -> String:
	var text: String = REASONS.get(code, UNKNOWN_REASON % code)
	if detail != "": text += " (" + detail + ")"
	return text

static func known(code: String) -> bool:
	return REASONS.has(code)

static func t(key: String, args: Array = []) -> String:
	var text: String = S.get(key, key)
	return text % args if not args.is_empty() else text
