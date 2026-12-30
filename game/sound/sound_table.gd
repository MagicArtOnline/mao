extends RefCounted
## Every sound of the game by name. A new sound is a row here and its files in files/ (tools/sound makes most of them; SOURCES.json lists all).
##
## files: the file's name and how many variations there are (0: the one file without a number). bus: buses.gd. db: how loud. spread: how
## much each time may differ, decibels and share of the pitch. near: metres up to which it is as loud as db says; reach: where it is gone;
## without near it has no place and sounds in the middle. rank: who stays when too many sound at once, 0 to 9. gap: seconds before the same
## sound may start again. loop: seconds it takes to come and go; it sounds for as long as something holds it (voices.gd).
const Buses = preload("res://sound/buses.gd")
const FOLDER := "res://sound/files/"
const FOOT := {"bus": Buses.AIR, "db": -15.0, "spread": Vector2(1.5, 0.05), "near": 2.5, "reach": 25.0, "rank": 4, "gap": 0.09}
const HIT := {"bus": Buses.AIR, "db": -7.0, "spread": Vector2(1.5, 0.07), "near": 3.0, "reach": 45.0, "rank": 5, "gap": 0.05}
const ROLL := {"bus": Buses.AIR, "db": -2.0, "near": 2.5, "reach": 25.0, "rank": 3, "loop": 0.18}
const PRESS := {"bus": Buses.INTERFACE, "db": -17.0, "spread": Vector2(0.8, 0.02), "rank": 8, "gap": 0.04}
const ROWS := {
	# ---- magic
	"heat_gather": {"files": ["heat_gather", 3], "bus": Buses.MAGIC, "db": -18.0, "spread": Vector2(1.0, 0.03), "near": 2.0, "reach": 30.0, "rank": 7},
	"heat_small": {"files": ["heat_small", 3], "bus": Buses.MAGIC, "db": -11.0, "spread": Vector2(1.0, 0.05), "near": 3.0, "reach": 60.0, "rank": 8},
	"heat_large": {"files": ["heat_large", 3], "bus": Buses.MAGIC, "db": -6.0, "spread": Vector2(1.0, 0.05), "near": 4.0, "reach": 90.0, "rank": 9},
	"steam": {"files": ["steam", 2], "bus": Buses.MAGIC, "db": -20.0, "spread": Vector2(1.0, 0.08), "near": 2.5, "reach": 25.0, "rank": 5},
	"push": {"files": ["push", 3], "bus": Buses.MAGIC, "db": -9.0, "spread": Vector2(1.0, 0.05), "near": 4.0, "reach": 80.0, "rank": 9},
	"push_weight": {"files": ["push_weight", 2], "bus": Buses.MAGIC, "db": -6.0, "spread": Vector2(0.8, 0.04), "near": 6.0, "reach": 120.0, "rank": 8},
	"refused": {"files": ["refused", 3], "bus": Buses.MAGIC, "db": -15.0, "spread": Vector2(0.6, 0.02), "near": 2.5, "reach": 20.0, "rank": 8, "gap": 0.2},
	"ring_full": {"files": ["ring_full", 0], "bus": Buses.MAGIC, "db": -17.0, "rank": 9, "gap": 2.0},
	"store_grew": {"files": ["ring_full", 0], "bus": Buses.MAGIC, "db": -12.0, "pitch": 0.75, "rank": 9, "gap": 2.0},
	"breath_in": {"files": ["breath_in", 0], "bus": Buses.MAGIC, "db": -24.0, "rank": 7},
	"breath_out": {"files": ["breath_out", 0], "bus": Buses.MAGIC, "db": -25.0, "rank": 7},
	"fire_small": {"files": ["fire_small", 0], "bus": Buses.AIR, "db": -5.0, "near": 2.2, "reach": 40.0, "rank": 6, "loop": 0.5},
	"mana_flow": {"files": ["mana_flow", 0], "bus": Buses.MAGIC, "db": -17.0, "rank": 6, "loop": 1.6},
	"place_frost": {"files": ["place_frost", 0], "bus": Buses.AIR, "db": -13.0, "near": 5.0, "reach": 45.0, "rank": 6, "loop": 2.0},
	"place_roots": {"files": ["place_roots", 0], "bus": Buses.AIR, "db": -7.0, "near": 3.0, "reach": 26.0, "rank": 6, "loop": 2.0},
	# ---- the closer look
	"read_open": {"files": ["read_open", 0], "bus": Buses.WORLD, "db": -17.0, "rank": 8},
	"read_close": {"files": ["read_close", 0], "bus": Buses.WORLD, "db": -20.0, "rank": 7},
	"read_tone": {"files": ["read_tone", 0], "bus": Buses.WORLD, "db": -11.0, "near": 3.0, "reach": 40.0, "rank": 8, "loop": 0.7},
	# ---- the body
	"step_grass": {"files": ["step_grass", 5], "like": FOOT},
	"step_earth": {"files": ["step_earth", 5], "like": FOOT},
	"step_gravel": {"files": ["step_gravel", 5], "like": FOOT},
	"step_stone": {"files": ["step_stone", 5], "like": FOOT},
	"step_wood": {"files": ["step_wood", 5], "like": FOOT},
	"step_sand": {"files": ["step_sand", 5], "like": FOOT},
	"step_snow": {"files": ["step_snow", 5], "like": FOOT},
	"step_mud": {"files": ["step_mud", 5], "like": FOOT},
	"step_water": {"files": ["step_water", 5], "like": FOOT},
	"land": {"files": ["land", 3], "bus": Buses.AIR, "db": -12.0, "spread": Vector2(1.0, 0.05), "near": 2.5, "reach": 30.0, "rank": 6},
	"sit": {"files": ["sit", 2], "bus": Buses.AIR, "db": -22.0, "spread": Vector2(1.0, 0.04), "near": 2.5, "reach": 15.0, "rank": 4},
	"cloth": {"files": ["cloth", 5], "bus": Buses.AIR, "db": -31.0, "spread": Vector2(2.0, 0.08), "near": 2.5, "reach": 12.0, "rank": 1, "gap": 0.2},
	"dig": {"files": ["dig", 3], "bus": Buses.AIR, "db": -12.0, "spread": Vector2(1.0, 0.06), "near": 3.0, "reach": 35.0, "rank": 6},
	"fill": {"files": ["fill", 3], "bus": Buses.AIR, "db": -12.0, "spread": Vector2(1.0, 0.06), "near": 3.0, "reach": 35.0, "rank": 6},
	# ---- the hands and the bag
	"take": {"files": ["take", 3], "bus": Buses.AIR, "db": -17.0, "spread": Vector2(1.5, 0.06), "near": 2.5, "reach": 18.0, "rank": 5},
	"take_plant": {"files": ["take_plant", 3], "bus": Buses.AIR, "db": -17.0, "spread": Vector2(1.5, 0.06), "near": 2.5, "reach": 18.0, "rank": 5},
	"stow": {"files": ["stow", 3], "bus": Buses.AIR, "db": -20.0, "spread": Vector2(1.5, 0.05), "near": 2.5, "reach": 15.0, "rank": 5},
	# ---- things
	"hit_stone_soft": {"files": ["hit_stone_soft", 3], "like": HIT},
	"hit_stone_hard": {"files": ["hit_stone_hard", 3], "like": HIT},
	"hit_wood_soft": {"files": ["hit_wood_soft", 3], "like": HIT},
	"hit_wood_hard": {"files": ["hit_wood_hard", 3], "like": HIT},
	"hit_metal_soft": {"files": ["hit_metal_soft", 3], "like": HIT, "db": -13.0},
	"hit_metal_hard": {"files": ["hit_metal_hard", 3], "like": HIT, "db": -11.0},
	"hit_clay_soft": {"files": ["hit_clay_soft", 3], "like": HIT},
	"hit_clay_hard": {"files": ["hit_clay_hard", 3], "like": HIT},
	"hit_cloth_soft": {"files": ["hit_cloth_soft", 2], "like": HIT},
	"hit_cloth_hard": {"files": ["hit_cloth_hard", 2], "like": HIT},
	"splash": {"files": ["splash", 1], "bus": Buses.AIR, "db": -9.0, "spread": Vector2(1.5, 0.12), "near": 3.0, "reach": 45.0, "rank": 6},
	"roll_stone": {"files": ["roll_stone", 0], "like": ROLL},
	"roll_wood": {"files": ["roll_wood", 0], "like": ROLL},
	"roll_metal": {"files": ["roll_metal", 0], "like": ROLL},
	"roll_clay": {"files": ["roll_clay", 0], "like": ROLL},
	# ---- the open air
	"wind_low": {"files": ["wind_low", 0], "bus": Buses.AIR, "db": -9.0, "rank": 9, "loop": 3.0},
	"wind_high": {"files": ["wind_high", 0], "bus": Buses.AIR, "db": -6.0, "rank": 9, "loop": 3.0},
	"leaves": {"files": ["leaves", 0], "bus": Buses.AIR, "db": -14.0, "rank": 7, "loop": 3.0},
	"insects": {"files": ["insects", 0], "bus": Buses.AIR, "db": -19.0, "rank": 7, "loop": 4.0},
	"stream": {"files": ["stream", 0], "bus": Buses.AIR, "db": -7.0, "near": 2.6, "reach": 34.0, "rank": 7, "loop": 1.5},
	"camp_fire": {"files": ["fire_camp", 0], "bus": Buses.AIR, "db": -5.0, "near": 2.4, "reach": 36.0, "rank": 7, "loop": 1.0},
	"blackbird": {"files": ["bird_blackbird", 8], "bus": Buses.AIR, "db": -4.0, "spread": Vector2(3.0, 0.02), "near": 6.0, "reach": 90.0, "rank": 2},
	"tit": {"files": ["bird_tit", 3], "bus": Buses.AIR, "db": -9.0, "spread": Vector2(3.0, 0.04), "near": 6.0, "reach": 90.0, "rank": 2},
	"owl": {"files": ["bird_owl", 2], "bus": Buses.AIR, "db": -5.0, "spread": Vector2(2.0, 0.03), "near": 8.0, "reach": 130.0, "rank": 2},
	"hut_creak": {"files": ["hut_creak", 3], "bus": Buses.AIR, "db": -14.0, "spread": Vector2(3.0, 0.10), "near": 3.0, "reach": 24.0, "rank": 2},
	# ---- the menus
	"ui_hover": {"files": ["ui_hover", 3], "like": PRESS, "db": -29.0, "rank": 1, "gap": 0.05},
	"ui_press": {"files": ["ui_press", 3], "like": PRESS},
	"bag_open": {"files": ["bag_open", 2], "like": PRESS, "db": -20.0, "gap": 0.2},
	"ui_open": {"files": ["ui_open", 0], "like": PRESS, "db": -22.0},
	"ui_close": {"files": ["ui_close", 0], "like": PRESS, "db": -23.0},
	"ui_save": {"files": ["ui_save", 0], "like": PRESS, "db": -17.0},
	"ui_error": {"files": ["ui_error", 0], "like": PRESS, "db": -15.0},
	"ui_page": {"files": ["page", 3], "like": PRESS, "db": -22.0},
	# ---- what the game tells
	"news_small": {"files": ["found", 0], "bus": Buses.INTERFACE, "db": -20.0, "spread": Vector2(0.5, 0.0), "rank": 8, "gap": 0.35},
	"news_great": {"files": ["great_place", 0], "bus": Buses.INTERFACE, "db": -14.0, "rank": 9, "gap": 1.0},
	"news_level": {"files": ["level", 0], "bus": Buses.INTERFACE, "db": -14.0, "rank": 9, "gap": 1.0},
}
const USUAL := {"db": 0.0, "spread": Vector2.ZERO, "pitch": 1.0, "rank": 5, "gap": 0.05}

## A row with everything it leaves out filled in; {} for a name there is none of.
static func row(name: String) -> Dictionary:
	if not ROWS.has(name): return {}
	var out: Dictionary = USUAL.duplicate()
	out.merge(ROWS[name].get("like", {}), true)
	out.merge(ROWS[name], true)
	return out

static func paths(name: String) -> PackedStringArray:
	var files: Array = ROWS[name].files
	var out := PackedStringArray()
	for i in maxi(files[1], 1):
		var stem: String = files[0] if files[1] == 0 else "%s_%d" % [files[0], i + 1]
		out.append(FOLDER + stem + (".wav" if ResourceLoader.exists(FOLDER + stem + ".wav") else ".ogg"))
	return out
