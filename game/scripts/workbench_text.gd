extends RefCounted
## Every string the spell workbench and the lab show, in one place, so a later localisation touches only this file.
## English only for now. t("key", [args]) formats with % when args are given.
##
## Refusals and validation failures are CODES, not sentences. A code is a stable machine name: the core's reason names
## keep the core's PascalCase ("MissingInput", "TooManyRepeats"), the cast statuses keep the core's CastStatus names
## ("OutOfContact"), and everything the adapter or the lab adds is lower snake_case ("busy", "save_version_unsupported",
## "outside_site"). The one table REASONS maps code -> English; reason(code) looks it up and an unknown code is shown as
## "Refused (code X)" so it is visible and searchable instead of blank. Tests assert codes; text is for people.
const S := {
	"title": "Spell workbench (lab experiment)",
	"hint": "Tab opens, Esc closes. Build a graph, pick a target, Cast. Nothing here changes the world except Cast.",
	"palette": "Add node",
	"undo": "Undo", "redo": "Redo", "new": "New", "save": "Save", "load": "Load", "close": "Close",
	"example": "Example", "example_load": "Load example",
	"remove": "Remove",
	"none": "(none)",
	"target": "Target", "cast": "Cast", "step": "Step beat", "auto_beat": "Run beats automatically",
	"validation_ok": "Graph is valid.",
	"validation_bad": "Invalid: %s",
	"lab_saved": "Saved committed lab state.", "lab_loaded": "Loaded saved state.",
	"lab_reset": "Lab reset (existing save retained).",
	"lab_load_refused": "Invalid or incompatible save (%s); state unchanged.",
	"world_saved": "World saved: mana, magic state, terrain, material.",
	"world_loaded": "World loaded. Player returned to the lab.",
	"world_load_refused": "Invalid world save (%s); live state unchanged.",
	"refused_plain": "%s: %s",
	"site_result": "%s \u2022 %s \u2022 %d mana",
	"hud_mana": "Mana %d/%d",
	"slot_1": "Heat", "slot_2": "Push", "slot_3": "Both", "slot_4": "Dig", "slot_5": "Fill",
	"validation_title": "Validation",
	"trace_title": "Trace",
	"trace_empty": "No cast yet.",
	"cast_accepted": "Cast accepted (instance %d) at beat %d.",
	"cast_refused": "Cast refused: %s. Nothing was debited.",
	"busy": "A spell is still running; step or wait until it finishes.",
	"finished": "Spell finished at beat %d.",
	"row_ok": "beat %d  %s %s: applied, cost %d%s",
	"row_refused": "beat %d  %s %s: refused (%s)%s",
	"read_line": "beat %d  %s read %s: %s %d..%d",
	"read_absent": "beat %d  %s read %s: nothing to read",
	"read_typed": "beat %d  %s read %s by %s: %s %d..%d (sampled at beat %d, valid for %d beats)",
	"read_typed_unknown": "beat %d  %s read %s by %s: unknown, %s (sampled at beat %d)",
	"decision": "beat %d  %s decided %s",
	"safe_trace_title": "Trace (safe view)",
	"entry_line": "beat %d  instance %d  #%d  %s %s %s  %s",
	"order_label": "%s: served %d of %d",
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
	"run_record_missing": "run record missing",
	"run_record_bad": "run record has a bad direction",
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
