extends RefCounted
## The sections of the game screen, left to right. A new section is a row here, its page (a script that extends page.gd), a key in
## scripts/controls.gd and its name in the text table as "screen_<id>". README.md in this folder walks through it.
const Controls = preload("res://scripts/controls.gd")
const ROWS := [
	{"id": "character", "icon": "person", "action": Controls.SCREEN_CHARACTER, "page": "res://screens/character/character_page.gd"},
	{"id": "bag", "icon": "bag", "action": Controls.SCREEN_BAG, "page": "res://screens/bag/bag_page.gd"},
	{"id": "spells", "icon": "spellbook", "action": Controls.SCREEN_SPELLS, "page": "res://screens/spells/spells_page.gd"},
]

static func index_of(id: String) -> int:
	return maxi(ROWS.find_custom(func(row: Dictionary) -> bool: return row.id == id), 0)

## The section whose key was pressed, or "".
static func asked_by(event: InputEvent) -> String:
	for row in ROWS:
		if Controls.pressed(event, row.action): return row.id
	return ""
