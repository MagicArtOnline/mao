extends RefCounted
## How much of the sky reaches every place in the editable site, so that dug and closed spaces are darker than the open yard.
##
## It is worked out from the cells alone (a solidity function), never from a mesh, so it is the same for every terrain backend
## and does not care what shape the ground is drawn in. SkyCells.cs does the arithmetic and says how; this script reads the
## cells, keeps the 3D texture that shaders/sky_light.gdshaderinc reads by world position, and fades a change in.
## Purely visual: nothing here is saved, and no rule reads it.
const SkyCells = preload("res://look/station/SkyCells.cs")
## Seconds in which the picture passes from the light before an edit to the light after it.
const FADE := 0.3

## Red: light, already multiplied by green. Green: 1 in air, 0 in earth. Dividing after filtering leaves the earth out.
## Laid out x, z, y, so that one image is one layer.
var texture := ImageTexture3D.new()
var cells := SkyCells.new()
## What the last read or change took on the CPU, in microseconds.
var last_usec := 0
var _size: Vector3i
var _age := 0.0
var _layers: Array[Image] = []

## size: the site in cells. ground: the height below which the land around it is solid. Everything starts as open sky.
func _init(size: Vector3i, ground: int) -> void:
	_size = size
	cells.Setup(size, ground)
	_rehearse()
	var texels: Vector3i = cells.Texels()
	for y in texels.y: _layers.append(_layer(y))
	texture.create(Image.FORMAT_RG8, texels.x, texels.z, texels.y, false, _layers)

## .NET compiles a method when it is first called, which would cost the first cut several milliseconds in one frame. So a tiny
## site is cut once here, while the scene is still loading.
func _rehearse() -> void:
	var tiny := SkyCells.new()
	tiny.Setup(Vector3i.ONE * 4, 2)
	var earth := PackedByteArray()
	earth.resize(64)
	earth.fill(1)
	tiny.Read(earth)
	for solid in 2: tiny.Change([Vector3i(1, 3, 1), Vector3i(1, 2, 1)] as Array[Vector3i], PackedByteArray([solid, solid]))
	tiny.Fade(0.5)
	tiny.TakeLayers()
	tiny.Layer(0)

## Reads the whole site and shows its light at once.
func read(solid: Callable) -> void:
	var started := Time.get_ticks_usec()
	var now := PackedByteArray()
	for x in _size.x:
		for y in _size.y:
			for z in _size.z: now.append(1 if solid.call(Vector3i(x, y, z)) else 0)
	cells.Read(now)
	_upload()
	last_usec = Time.get_ticks_usec() - started

## The given cells may have changed. Works out the new light; advance() then brings it into the picture.
func change(solid: Callable, changed: Array) -> void:
	var started := Time.get_ticks_usec()
	var places: Array[Vector3i] = []
	places.assign(changed)
	var now := PackedByteArray()
	for cell in places: now.append(1 if solid.call(cell) else 0)
	cells.Change(places, now)
	_age = 0.0
	last_usec = Time.get_ticks_usec() - started

## Moves the picture on by delta seconds. True while something was still fading.
func advance(delta: float) -> bool:
	if cells.Settled(): return false
	_age += delta
	cells.Fade(minf(_age / FADE, 1.0))
	_upload()
	return true

func settled() -> bool: return cells.Settled()

func _layer(y: int) -> Image:
	var texels: Vector3i = cells.Texels()
	return Image.create_from_data(texels.x, texels.z, false, Image.FORMAT_RG8, cells.Layer(y))

func _upload() -> void:
	for y: int in cells.TakeLayers(): _layers[y] = _layer(y)
	texture.update(_layers)
