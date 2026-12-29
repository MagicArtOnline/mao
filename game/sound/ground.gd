extends RefCounted
## What is under the player's feet, as the name of a step sound: grass, earth, gravel, stone, wood, sand, snow, mud or water.
const Materials = preload("res://look/fx/materials.gd")
const ManaPlaces = preload("res://scripts/mana_places.gd")
const Land = preload("res://look/station/land.gd")
## A thing that is stood on, by its material.
const OF_THING := {"stone": "stone", "wood": "wood", "metal": "stone", "clay": "stone", "cloth": "earth"}
## The generated land's grounds (look/station/regions.gd) that have no step of their own.
const OF_LAND := {"heath": "grass", "rock": "stone", "glass": "stone", "ash": "sand"}
const FEET := 0.9
## The half width of the stream where a foot gets wet, and how much of a cover makes it the ground.
const WET := 1.15
const MOST := 0.5
## This far under the untouched site the player stands in a pit that was dug.
const DUG := -0.35

static func under(lab) -> String:
	var at: Vector3 = lab.player.global_position
	var hit: Dictionary = lab._ray(at, at + Vector3.DOWN * (FEET + 0.6), [lab.player.get_rid()])
	if hit.get("collider") is Object and hit.collider.has_meta("target_id"): return OF_THING[Materials.name_of(hit.collider)]
	if lab._at_lab():
		if Vector2(at.x, at.z).distance_to(ManaPlaces.ROWS.frost.at) < ManaPlaces.FROST_STAIN: return "snow"
		var own: Rect2 = lab.look.own_ground()
		if "land" in lab.look and (stream_of(lab) == null or own.has_point(Vector2(at.x, at.z))): return _of_station(lab.look.land, at)
	var stream: Node3D = stream_of(lab)
	if stream == null: return "earth"
	if stream.WaterAt(at.x, at.z) > at.y - FEET + 0.05: return "water"
	var name: String = stream.GroundAt(at.x, at.z)
	return OF_LAND.get(name, name)

## The generated land, or null with the closed scenery.
static func stream_of(lab) -> Node3D:
	return lab.open_land.stream if "open_land" in lab and lab.open_land != null else null

static func _of_station(land: RefCounted, at: Vector3) -> String:
	if absf(at.x - Land.stream_x(at.z)) < WET and Land.stream_run(at.z) > MOST: return "water"
	if Land.SITE.has_point(Vector2(at.x, at.z)) and at.y - FEET < DUG: return "earth"
	var cover: Color = land.cover_at(at.x, at.z)
	if cover.g > MOST: return "sand"
	if cover.r > MOST: return "gravel"
	return "earth" if cover.a > MOST else "grass"
