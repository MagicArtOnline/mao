extends RefCounted
## How much of the sky reaches every place in the editable site, so that dug and closed spaces are darker than the open yard.
##
## It is worked out from the cells alone (a solidity function), never from a mesh, so it is the same for every terrain backend
## and does not care what shape the ground is drawn in. Three steps, and an edit repeats each only where its result can differ:
##   rays    from the middle of every empty cell a fixed fan of rays goes up; those that leave the site count
##   spread  light passes on from cell to cell for a few cells, weaker each time, so a passage darkens gradually
##   texels  two per metre, smoothed between cells that are joined by an opening, never through or around a corner of earth
## The result is a small 3D texture. shaders/sky_light.gdshaderinc reads it by world position. A change fades in (FADE seconds).
## Purely visual: nothing here is saved, and no rule reads it.

## Seconds in which the picture passes from the light before an edit to the light after it.
const FADE := 0.3
## A place that sees this share of the fan counts as open: a wall on one side alone does not make it a cave.
const OPEN := 0.62
## What a cell passes on to the next one, and over how many cells.
const SPREAD := 0.5
const REACH := 5
## With more changed cells than this (a load, a reset) everything is worked out again, which bounds the cost.
const MANY := 32
## The fan: [rays in the ring, share of the way up (sine of the height angle), turn in degrees]. Every ray stands for the same
## part of the sky, and the fan looks the same from all four sides.
const RINGS := [[12, 0.125, 0.0], [16, 0.417, 11.25], [12, 0.708, 0.0], [8, 0.917, 22.5]]
const RAYS := 48
## Texels per cell, and cells kept around the site.
const FINE := 2
const MARGIN := 1

## Red: light, already multiplied by green. Green: 1 in air, 0 in earth. Dividing after filtering leaves the earth out.
## Laid out x, z, y, so that one image is one layer.
var texture := ImageTexture3D.new()
## Cells whose light was worked out again by the last change, and what that took on the CPU.
var recomputed := 0
var last_usec := 0
var _size: Vector3i
var _ground: int
var _cells: Vector3i
var _texels: Vector3i
var _solid := PackedByteArray()
var _roof := 0                    # no earth at this height or above; may be too high after digging, never too low
var _seen := PackedInt64Array()   # one bit per ray that reaches the sky
var _layers: Array = []           # light after 0..REACH steps of spreading; 0 is the rays alone
var _rays: Array = []             # per ray, the cells it passes, relative to where it starts
var _around: Array = []           # index steps to the six neighbours
var _target := PackedByteArray()
var _shown := PackedByteArray()
var _from := PackedByteArray()
var _fading := {}                 # byte index of every texel that is not there yet
var _age := 0.0
var _slices: Array[Image] = []

## size: the site in cells. ground: the height below which the land around it is solid. Everything starts as open sky.
func _init(size: Vector3i, ground: int) -> void:
	_size = size
	_ground = ground
	_cells = size + Vector3i.ONE * MARGIN * 2
	_texels = _cells * FINE
	_around = [_cells.y * _cells.z, -_cells.y * _cells.z, _cells.z, -_cells.z, 1, -1]
	_rays = _fan(_cells)
	_shown.resize(_texels.x * _texels.y * _texels.z * 2)
	_shown.fill(255)
	_target = _shown.duplicate()
	for y in _texels.y: _slices.append(_slice(y))
	texture.create(Image.FORMAT_RG8, _texels.x, _texels.z, _texels.y, false, _slices)

## Where the texture's low corner lies, seen from the low corner of the site.
static func corner() -> Vector3:
	return -Vector3.ONE * MARGIN

## Reads the whole site and shows its light at once.
func read(solid: Callable) -> void:
	var started := Time.get_ticks_usec()
	_solid.resize(_cells.x * _cells.y * _cells.z)
	_roof = _ground
	for x in _cells.x:
		for y in _cells.y:
			for z in _cells.z:
				var cell := Vector3i(x, y, z) - Vector3i.ONE * MARGIN
				var inside := _inside(cell)
				var earth: bool = solid.call(cell) if inside else cell.y < _ground
				_solid[_index(cell)] = 1 if earth else 0
				if earth: _roof = maxi(_roof, cell.y + 1)
	_all()
	_shown = _target.duplicate()
	_fading.clear()
	_upload(range(_texels.y))
	last_usec = Time.get_ticks_usec() - started

## The given cells may have changed. Works out the new light; advance() then brings it into the picture.
func change(solid: Callable, cells: Array) -> void:
	if _solid.is_empty(): return
	var started := Time.get_ticks_usec()
	var changed: Array[Vector3i] = []
	for cell: Vector3i in cells:
		if not _inside(cell): continue
		var now := 1 if solid.call(cell) else 0
		if _solid[_index(cell)] == now: continue
		_solid[_index(cell)] = now
		if now: _roof = maxi(_roof, cell.y + 1)
		changed.append(cell)
	recomputed = 0
	if changed.is_empty(): return
	if changed.size() > MANY: _all()
	else: _some(changed)
	_from = _shown.duplicate()
	_age = 0.0
	last_usec = Time.get_ticks_usec() - started

## Moves the picture on by delta seconds. True while something was still fading.
func advance(delta: float) -> bool:
	if _fading.is_empty(): return false
	_age += delta
	var part := minf(_age / FADE, 1.0)
	var touched := {}
	var layer := _texels.x * _texels.z * 2
	for at: int in _fading:
		_shown[at] = _target[at] if part >= 1.0 else roundi(lerpf(_from[at], _target[at], part))
		touched[at / layer] = true
	if part >= 1.0: _fading.clear()
	_upload(touched.keys())
	return true

func settled() -> bool: return _fading.is_empty()

## The light worked out for a cell, 0 (none, or earth) to 1 (open sky); where the picture is heading, not what it shows now.
func light(cell: Vector3i) -> float: return _layers[REACH][_index(cell)]

## The light the texture holds at a point of the site (metres from its low corner), filtered as a plain texture read would.
func shown(at: Vector3) -> float:
	var p := (at - corner()) * FINE - Vector3.ONE * 0.5
	var low := Vector3i(p.floor())
	var part := p - Vector3(low)
	var sum := 0.0
	var weight := 0.0
	for i in 8:
		var side := Vector3i(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		var t := (low + side).clamp(Vector3i.ZERO, _texels - Vector3i.ONE)
		var w := (part.x if side.x else 1.0 - part.x) * (part.y if side.y else 1.0 - part.y) * (part.z if side.z else 1.0 - part.z)
		var byte := _byte(t)
		sum += w * _shown[byte]
		weight += w * _shown[byte + 1]
	return sum / weight if weight > 0.0 else 0.0

func _inside(cell: Vector3i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.z >= 0 and cell.x < _size.x and cell.y < _size.y and cell.z < _size.z

func _index(cell: Vector3i) -> int:
	return ((cell.x + MARGIN) * _cells.y + cell.y + MARGIN) * _cells.z + cell.z + MARGIN

func _byte(texel: Vector3i) -> int:
	return ((texel.y * _texels.z + texel.z) * _texels.x + texel.x) * 2

## The cells each ray passes after the one it starts in, until it is above anything the site can hold or past its side.
static func _fan(cells: Vector3i) -> Array:
	var rays := []
	for ring in RINGS:
		for i in ring[0]:
			var turn: float = deg_to_rad(ring[2]) + TAU * i / ring[0]
			var flat := sqrt(1.0 - float(ring[1]) * float(ring[1]))
			var way := Vector3(cos(turn) * flat, ring[1], sin(turn) * flat)
			var steps: Array[Vector3i] = []
			var cell := Vector3i.ZERO
			var forward := Vector3i(way.sign())
			# distance along the ray to the next wall of the grid on each axis, starting from the middle of a cell
			var stride := Vector3(INF, INF, INF)
			for axis in 3:
				if absf(way[axis]) > 0.0001: stride[axis] = 1.0 / absf(way[axis])
			var next := stride * 0.5
			while true:
				var axis := next.min_axis_index()
				cell[axis] += forward[axis]
				next[axis] += stride[axis]
				if cell.y >= cells.y or absi(cell.x) >= cells.x or absi(cell.z) >= cells.z: break
				steps.append(cell)
			rays.append(steps)
	return rays

## Whether that ray leaves the site upwards from that cell. Past the side it is under the land, or in the open.
func _reaches_sky(cell: Vector3i, ray: int) -> bool:
	for step: Vector3i in _rays[ray]:
		var at := cell + step
		if at.y >= _roof: return true
		if at.x < -MARGIN or at.z < -MARGIN or at.x >= _size.x + MARGIN or at.z >= _size.z + MARGIN: return at.y >= _ground
		if _solid[_index(at)]: return false
	return true

func _look_up(cell: Vector3i) -> int:
	var seen := 0
	if cell.y >= _roof: return (1 << RAYS) - 1
	for ray in RAYS:
		if _reaches_sky(cell, ray): seen |= 1 << ray
	return seen

## The share of the fan that reaches the sky, as light: open from OPEN on.
static func _opened(seen: int) -> float:
	if seen == (1 << RAYS) - 1: return 1.0
	var count := 0
	while seen != 0:
		seen &= seen - 1
		count += 1
	return minf(1.0, count / (RAYS * OPEN))

func _spread(index: int, layer: int) -> float:
	if _solid[index]: return 0.0
	var own: float = _layers[0][index]
	if own >= 1.0: return 1.0
	var before: PackedFloat32Array = _layers[layer - 1]
	var best := 0.0
	for step: int in _around:
		var other := index + step
		if other >= 0 and other < before.size(): best = maxf(best, before[other])
	return own + (1.0 - own) * SPREAD * best

func _all() -> void:
	var count := _solid.size()
	_seen.resize(count)
	var rays := PackedFloat32Array()
	rays.resize(count)
	_layers = [rays]
	recomputed = 0
	var cells: Array[Vector3i] = []
	for x in range(-MARGIN, _size.x + MARGIN):
		for y in range(-MARGIN, _size.y + MARGIN):
			for z in range(-MARGIN, _size.z + MARGIN):
				var cell := Vector3i(x, y, z)
				var index := _index(cell)
				cells.append(cell)
				_seen[index] = 0 if _solid[index] else _look_up(cell)
				rays[index] = _opened(_seen[index])
				if not _solid[index]: recomputed += 1
	_layers[0] = rays
	for layer in range(1, REACH + 1):
		var after := PackedFloat32Array()
		after.resize(count)
		for index in count: after[index] = _spread(index, layer)
		_layers.append(after)
	for cell in cells: _draw(cell)

func _some(changed: Array[Vector3i]) -> void:
	# rays: only those that pass a changed cell can end differently
	var fresh := {}
	for cell in changed:
		var index := _index(cell)
		_seen[index] = 0 if _solid[index] else _look_up(cell)
		fresh[index] = cell
		for ray in RAYS:
			var bit := 1 << ray
			for step: Vector3i in _rays[ray]:
				var from := cell - step
				if from.y < 0: break
				if from.x < -MARGIN or from.z < -MARGIN or from.x >= _size.x + MARGIN or from.z >= _size.z + MARGIN: continue
				var other := _index(from)
				if _solid[other]: continue
				var open := not _solid[index] and _reaches_sky(from, ray)
				if open == (_seen[other] & bit != 0): continue
				_seen[other] ^= bit
				fresh[other] = from
	var redraw := {}
	for cell in changed: redraw[_index(cell)] = cell
	var dirty := {}
	for index: int in fresh:
		var now := _opened(_seen[index])
		if now == _layers[0][index] and not redraw.has(index): continue
		_layers[0][index] = now
		dirty[index] = fresh[index]
	# spread: each step can only differ next to where the step before did
	var first := dirty.duplicate()
	var looked := fresh.duplicate()
	for layer in range(1, REACH + 1):
		var near := first.duplicate()
		for index: int in dirty:
			var cell: Vector3i = dirty[index]
			near[index] = cell
			for side: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]:
				var beside := cell + side
				if beside.clamp(-Vector3i.ONE * MARGIN, _size + Vector3i.ONE * (MARGIN - 1)) == beside: near[_index(beside)] = beside
		dirty = {}
		for index: int in near:
			looked[index] = near[index]
			var now := _spread(index, layer)
			if now == _layers[layer][index]: continue
			_layers[layer][index] = now
			dirty[index] = near[index]
	recomputed = looked.size()
	redraw.merge(dirty)
	# a texel looks at the cells around its own
	var draw := {}
	for cell: Vector3i in redraw.values():
		for x in range(maxi(cell.x - 1, -MARGIN), mini(cell.x + 2, _size.x + MARGIN)):
			for y in range(maxi(cell.y - 1, -MARGIN), mini(cell.y + 2, _size.y + MARGIN)):
				for z in range(maxi(cell.z - 1, -MARGIN), mini(cell.z + 2, _size.z + MARGIN)): draw[Vector3i(x, y, z)] = true
	for cell: Vector3i in draw: _draw(cell)

## The eight texels of a cell: three parts its own light, one part its neighbours' on that side, on every axis. A neighbour
## around a corner takes part only when an empty cell joins the two, so two rooms that touch at an edge stay apart.
func _draw(cell: Vector3i) -> void:
	var home := _index(cell)
	var solid := _solid[home] != 0
	# nothing to smooth: earth, or air with only open air around it
	var plain := solid or cell.y > _roof
	var light_now: PackedFloat32Array = _layers[REACH]
	for octant in 8:
		var side := Vector3i(octant & 1, (octant >> 1) & 1, (octant >> 2) & 1)
		var value := 0.0 if solid else 1.0
		if not plain:
			var step := side * 2 - Vector3i.ONE
			var x := home + step.x * _cells.y * _cells.z if _kept(cell.x + step.x, _size.x) else -1
			var y_step := step.y * _cells.z if _kept(cell.y + step.y, _size.y) else 0
			var z_step := step.z if _kept(cell.z + step.z, _size.z) else 0
			var ax := x >= 0 and not _solid[x]
			var ay := y_step != 0 and not _solid[home + y_step]
			var az := z_step != 0 and not _solid[home + z_step]
			var axy := x >= 0 and y_step != 0 and (ax or ay) and not _solid[x + y_step]
			var axz := x >= 0 and z_step != 0 and (ax or az) and not _solid[x + z_step]
			var ayz := y_step != 0 and z_step != 0 and (ay or az) and not _solid[home + y_step + z_step]
			var axyz := x >= 0 and y_step != 0 and z_step != 0 and (axy or axz or ayz) and not _solid[x + y_step + z_step]
			var sum := 27.0 * light_now[home]
			var weight := 27.0
			if ax: sum += 9.0 * light_now[x]; weight += 9.0
			if ay: sum += 9.0 * light_now[home + y_step]; weight += 9.0
			if az: sum += 9.0 * light_now[home + z_step]; weight += 9.0
			if axy: sum += 3.0 * light_now[x + y_step]; weight += 3.0
			if axz: sum += 3.0 * light_now[x + z_step]; weight += 3.0
			if ayz: sum += 3.0 * light_now[home + y_step + z_step]; weight += 3.0
			if axyz: sum += light_now[x + y_step + z_step]; weight += 1.0
			value = sum / weight
		var byte := _byte((cell + Vector3i.ONE * MARGIN) * FINE + side)
		var light_byte := roundi(value * 255.0)
		var air := 0 if solid else 255
		var fresh := _target[byte + 1] != air
		if fresh:
			# earth became air or air became earth: there is no light from before to fade from
			_shown[byte] = light_byte
			_shown[byte + 1] = air
			_target[byte + 1] = air
		_target[byte] = light_byte
		if fresh or _shown[byte] != light_byte: _fading[byte] = true
		else: _fading.erase(byte)

static func _kept(at: int, size: int) -> bool:
	return at >= -MARGIN and at < size + MARGIN

func _slice(y: int) -> Image:
	var length := _texels.x * _texels.z * 2
	return Image.create_from_data(_texels.x, _texels.z, false, Image.FORMAT_RG8, _shown.slice(y * length, (y + 1) * length))

func _upload(layers: Array) -> void:
	for y: int in layers: _slices[y] = _slice(y)
	texture.update(_slices)
