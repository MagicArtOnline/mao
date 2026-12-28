extends RefCounted
## How each kind of spell step is presented: its category, icon and readable name. Presentation only: which kinds exist and
## what they do comes from MAO.Core's registry. A kind that is not listed still shows, under its raw id with a plain icon.
const Text = preload("res://scripts/workbench_text.gd")
const Icons = preload("res://ui/icons.gd")
## Category order is the palette's order.
const CATEGORIES := {
	"flow": ["start@1", "when@1", "wait@1", "wait@2"],
	"observe": ["find@1", "read@1", "read@2", "const@1", "compare@1"],
	"act": ["heat@1", "push@1", "channel@1", "anchor@1"],
	"memory": ["remember@2", "recall@1", "recall@2"],
}

static func category(kind: String) -> String:
	for key in CATEGORIES:
		if kind in CATEGORIES[key]: return key
	return "flow"

static func icon(kind: String) -> String:
	if kind == "wait@2": return "repeat"
	var base := kind.get_slice("@", 0)
	return base if Icons.has(base) else "node"

static func title(kind: String) -> String:
	return _word("step_" + kind, kind)

## A port, parameter or choice under its readable name, or as the core spells it when the table has no word for it.
static func port(port_name: String) -> String:
	return _word("port_" + port_name, port_name)

static func param(key: String) -> String:
	return _word("param_" + key, key)

static func choice(value: String) -> String:
	return _word("choice_" + value, value)

static func _word(key: String, fallback: String) -> String:
	return Text.S.get(key, fallback)

## The palette: [{category, kinds: [...]}] for the kinds the core offers; an unknown kind lands in "flow".
static func groups(kinds: Array) -> Array:
	var out: Array = []
	for key in CATEGORIES:
		var members := kinds.filter(func(k: String) -> bool: return category(k) == key)
		members.sort_custom(func(a: String, b: String) -> bool: return _rank(key, a) < _rank(key, b))
		if not members.is_empty(): out.append({"category": key, "kinds": members})
	return out

static func _rank(key: String, kind: String) -> int:
	var at: int = CATEGORIES[key].find(kind)
	return at if at >= 0 else 99
