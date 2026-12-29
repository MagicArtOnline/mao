extends RefCounted
## What the player can cast, as rows for the page of spells: the three recipes the hands know, the player's own spells (the one on the
## workbench and the one in its file) and the workbench's worked examples. Reads only.
const Text = preload("res://scripts/workbench_text.gd")
const Controls = preload("res://scripts/controls.gd")
const EditorModel = preload("res://adapters/magic_editor_model.gd")
const GROUPS := ["recipes", "own", "examples"]
const RECIPES := {"heat": [["heat"], Controls.RECIPE_HEAT], "push": [["push"], Controls.RECIPE_PUSH], "both": [["heat", "push"], Controls.RECIPE_BOTH]}

## [{id, group, title, about, icon, steps: [kind], acts: [heat and push, each once]}]
static func rows(workbench: Control) -> Array:
	var out: Array = []
	for id in RECIPES: out.append(_row(id, "recipes", "action_" + id, id, RECIPES[id][0]))
	if has_work(workbench): out.append(_spell("bench", "own", "spells_bench", workbench.editor))
	var saved: RefCounted = workbench.saved_document()
	if saved != null: out.append(_spell("saved", "own", "spells_saved", saved))
	for id in workbench.editor.example_names():
		var example := EditorModel.new()
		example.example(id)
		out.append(_spell(id, "examples", "example_" + id, example))
	return out

## Whether something of the player's lies on the workbench: more than the bare start.
static func has_work(workbench: Control) -> bool:
	return workbench.editor.state().nodes.size() > 1

static func _spell(id: String, group: String, title: String, document: RefCounted) -> Dictionary:
	return _row(id, group, title, "spellbook", document.state().nodes.map(func(node: Dictionary) -> String: return node.kind))

static func _row(id: String, group: String, title: String, icon: String, steps: Array) -> Dictionary:
	var acts := ["heat", "push"].filter(func(act: String) -> bool: return steps.any(func(step: String) -> bool: return step.get_slice("@", 0) == act))
	return {"id": id, "group": group, "title": Text.t(title), "about": Text.t("about_" + id), "icon": icon, "steps": steps, "acts": acts}
