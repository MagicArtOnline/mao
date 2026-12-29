extends RefCounted
## How each material answers heat and force, as amounts for the picture only: no rule reads this and nothing here is measured. A body
## says what it is made of with set_meta("material", name); without it, it is stone.
##
## heat: sparks, their speed; glow and cracks on the surface; lasting, the share of the glow that stays while it is hot; char (a picture of scorched wood or cloth, gone when it has cooled);
## steam, smoke, flame. push: dust, chips (their count) and the colour of a chip.
const DEFAULT := "stone"
const TABLE := {
	"stone": {"sparks": 1.0, "speed": 1.0, "glow": 1.0, "cracks": 0.9, "lasting": 0.8, "char": 0.0, "steam": 0.5, "smoke": 0.5, "flame": 0.75, "dust": 1.0, "chips": 12, "chip": Color("#6f675d")},
	"wood": {"sparks": 0.75, "speed": 0.7, "glow": 0.75, "cracks": 0.0, "lasting": 0.22, "char": 0.85, "steam": 0.3, "smoke": 1.5, "flame": 0.7, "dust": 0.6, "chips": 14, "chip": Color("#9a7550")},
	"metal": {"sparks": 1.9, "speed": 1.45, "glow": 1.35, "cracks": 0.0, "lasting": 0.12, "char": 0.0, "steam": 0.0, "smoke": 0.0, "flame": 0.0, "dust": 0.45, "chips": 0, "chip": Color("#8b8d92")},
	"clay": {"sparks": 0.5, "speed": 0.75, "glow": 0.8, "cracks": 0.0, "lasting": 0.35, "char": 0.3, "steam": 2.0, "smoke": 0.2, "flame": 0.0, "dust": 1.2, "chips": 9, "chip": Color("#a06a4c")},
	"cloth": {"sparks": 0.5, "speed": 0.6, "glow": 0.6, "cracks": 0.0, "lasting": 0.15, "char": 0.8, "steam": 0.4, "smoke": 1.7, "flame": 0.12, "dust": 1.3, "chips": 0, "chip": Color("#a89a80")},
	"plant": {"sparks": 0.3, "speed": 0.5, "glow": 0.4, "cracks": 0.0, "lasting": 0.08, "char": 0.8, "steam": 1.2, "smoke": 1.2, "flame": 0.25, "dust": 0.2, "chips": 5, "chip": Color("#6f7d50")},
	"earth": {"sparks": 0.2, "speed": 0.5, "glow": 0.35, "cracks": 0.0, "lasting": 0.2, "char": 0.4, "steam": 1.8, "smoke": 0.4, "flame": 0.0, "dust": 1.8, "chips": 14, "chip": Color("#5e4733")},
	"crystal": {"sparks": 0.8, "speed": 1.1, "glow": 0.9, "cracks": 0.4, "lasting": 0.5, "char": 0.0, "steam": 0.0, "smoke": 0.0, "flame": 0.0, "dust": 0.2, "chips": 8, "chip": Color("#77709c")},
}

static func of(name: String) -> Dictionary:
	return TABLE.get(name, TABLE[DEFAULT])

static func name_of(body: Object) -> String:
	var name := str(body.get_meta("material", DEFAULT)) if is_instance_valid(body) else DEFAULT
	return name if TABLE.has(name) else DEFAULT
