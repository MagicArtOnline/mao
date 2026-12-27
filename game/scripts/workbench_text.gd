extends RefCounted
## Every string the spell workbench shows, in one place, so a later localisation touches only this file.
## English only for now. t("key", [args]) formats with % when args are given. Reasons and places that come
## from MAO.Core (e.g. "TypeMismatch at r.obs>h.target") are shown verbatim and are deliberately NOT in here.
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
	"decision": "beat %d  %s decided %s",
	"saved": "Saved the graph to %s.",
	"save_failed": "Could not save the graph.",
	"no_save": "No saved graph.",
	"bad_file": "Not a workbench file (%s); the graph is unchanged.",
	"loaded": "Loaded the saved graph.",
	"load_refused": "Load refused: %s. The graph is unchanged.",
	"example_loaded": "Loaded example %s.",
	"param_refused": "Refused: %s",
}

static func t(key: String, args: Array = []) -> String:
	var text: String = S.get(key, key)
	return text % args if not args.is_empty() else text
