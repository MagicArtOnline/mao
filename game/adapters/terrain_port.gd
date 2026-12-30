extends RefCounted
## The lab's Terrain port (GDScript face). The delta list, bounds guard, foundation lock and the canonical
## save text are NOT here: they are MAO.Terrain, reached through TerrainBridge.cs exactly as the magic model
## reaches MAO.Core through MagicBridge.cs. This script adds what is engine-side only: choosing a backend,
## and keeping a view (hand-made chunks, Voxel Tools, hybrid) in step with the cells the rules changed.
## The view is a CACHE of the delta list: it can be thrown away and rebuilt, never read for truth.
## The plugin does not guard bounds; every request is judged by MAO.Terrain before the view sees it.
const SIZE := Vector3i(16, 8, 16)
const CHUNK_SIZE := 8
const DIRECTIONS := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]
const BACKENDS := ["handmade", "voxeltools", "hybrid"]
## Physics layer 1 holds all terrain colliders (bodies and the player already collide with it).
## Layer 2 is set on the Voxel Tools collider only, so the hybrid view can ask "does the plugin answer yet".
const LAYER_PROBE := 2
const VIEW_SCRIPTS := {
	"handmade": "res://scripts/chunk_view.gd",
	"voxeltools": "res://adapters/voxel_view.gd",
	"hybrid": "res://adapters/hybrid_view.gd",
}
var bridge = preload("res://adapters/TerrainBridge.cs").new()
var backend := "handmade"
var requested := "auto"
var fallback_reason := ""
var view: Node3D
## Cells the rules have changed, after the view has followed. For whoever shows more than the ground itself.
signal changed(cells: Array)
## While true a change is decided, but the view and whoever listens to `changed` do not hear of it yet: let_go() tells them.
var held_back := false
var _late: Array = []

static func voxel_addon_present() -> bool:
	return ClassDB.class_exists("VoxelTerrain") and ClassDB.can_instantiate("VoxelTerrain")

## The name asked for: argument, else env MAO_TERRAIN_BACKEND, else project setting mao/terrain/backend, else "auto".
static func requested_name(explicit: String = "") -> String:
	if explicit != "": return explicit
	var env := OS.get_environment("MAO_TERRAIN_BACKEND")
	if env != "": return env
	return str(ProjectSettings.get_setting("mao/terrain/backend", "auto"))

## {"backend": String, "reason": String}. reason is empty unless the answer is not what was asked for.
static func resolve(ask: String, addon_present: bool) -> Dictionary:
	if ask == "auto" or ask == "":
		return {"backend": "voxeltools" if addon_present else "handmade", "reason": "" if addon_present else "no Voxel Tools addon"}
	if ask == "handmade": return {"backend": "handmade", "reason": ""}
	if ask in ["voxeltools", "hybrid"]:
		if addon_present: return {"backend": ask, "reason": ""}
		return {"backend": "handmade", "reason": "%s requested, but the Voxel Tools addon is not loaded" % ask}
	return {"backend": "handmade", "reason": "unknown backend '%s'" % ask}

static func create(explicit: String = "", addon_present: bool = voxel_addon_present()):
	var port = (load("res://adapters/terrain_port.gd") as GDScript).new()
	port.requested = requested_name(explicit)
	var picked := resolve(port.requested, addon_present)
	port.backend = picked.backend
	port.fallback_reason = picked.reason
	return port

func backend_name() -> String:
	return backend

## One view node per port; the caller adds it to the tree and positions it.
func make_view() -> Node3D:
	view = (load(VIEW_SCRIPTS[backend]) as GDScript).new()
	view.port = self
	return view

# ---- rules: all MAO.Terrain ----
func contains(cell: Vector3i) -> bool: return bridge.Contains(cell)
func is_solid(cell: Vector3i) -> bool: return bridge.IsSolid(cell)
func baseline_solid(cell: Vector3i) -> bool: return bridge.BaselineSolid(cell)
func edit_count() -> int: return bridge.EditCount()
func edit_cells() -> Array: return bridge.EditCells()
## The status edit() would return, nothing changed. Lets a caller check its own preconditions in the
## terrain's order without copying the terrain rules.
func probe(cell: Vector3i, solid: bool) -> String: return bridge.Validate(cell, solid)
func export_json() -> String: return bridge.ExportJson()
## Chunk addresses (floor(cell / CHUNK_SIZE) per axis) are MAO.Terrain's; the terrain keeps no chunks, this port picks the size.
func chunk_of(cell: Vector3i) -> Vector3i: return bridge.ChunkOf(cell, CHUNK_SIZE)
## The distinct chunks that hold any of the cells, ascending: a view that caches per chunk refreshes just these.
func chunks_of(cells: Array) -> Array: return bridge.ChunksOf(cells, CHUNK_SIZE)
func edited_chunks() -> Array: return bridge.EditedChunks(CHUNK_SIZE)
## The saved edits inside one chunk, same text format as export_json().
func export_chunk_json(key: Vector3i) -> String: return bridge.ExportChunkJson(key, CHUNK_SIZE)

## Returns {"status": String, "changed": Array[Vector3i], "chunks": Array[Vector3i]}; the view follows the changed cells.
func edit(cell: Vector3i, solid: bool) -> Dictionary:
	var result: Dictionary = bridge.Edit(cell, solid)
	result["chunks"] = chunks_of(result.changed)
	_follow(result.changed)
	return result

func edit_box(mn: Vector3i, mx: Vector3i, solid: bool) -> Dictionary:
	var result: Dictionary = bridge.EditBox(mn, mx, solid)
	result["chunks"] = chunks_of(result.changed)
	_follow(result.changed)
	return result

## All-or-nothing. {"accepted": bool, "reason": String, "detail": String, "changed": Array, "chunks": Array}.
## "changed" is every cell that differs from the state before the import (not the whole site); "chunks" the chunks holding them.
func import_json(text: String) -> Dictionary:
	var result: Dictionary = bridge.ImportJson(text)
	result["chunks"] = chunks_of(result.changed)
	if result.accepted: _follow(result.changed)
	return result

func reset() -> void:
	var result := import_json("{\"version\":1,\"baseline\":\"%s\",\"edits\":[]}" % bridge.BaselineId())
	assert(result.accepted)

func baseline_id() -> String: return bridge.BaselineId()

## Retained-material bookkeeping of the lab: one block per baseline cell removed, one per cell added.
func material_balance() -> int:
	var total := 0
	for c in edit_cells(): total += -1 if is_solid(c) else 1
	return total

func _follow(cells: Array) -> void:
	if cells.is_empty(): return
	if held_back: return _late.append_array(cells)
	if view != null: view.apply(cells)
	changed.emit(cells)

func let_go() -> void:
	held_back = false
	var cells := _late
	_late = []
	_follow(cells)

func is_terrain_hit(hit: Dictionary) -> bool:
	return view != null and view.is_terrain_hit(hit)

## True when the view has nothing queued (the Voxel Tools view meshes and collides asynchronously).
func idle() -> bool:
	return view == null or view.idle()

## Count of cells where the view's own voxels disagree with the delta list. -1: the view keeps no copy.
func consistency() -> int:
	return -1 if view == null else view.consistency()
