extends VoxelGeneratorScript
## The "field-lab-v1" ridge as a Voxel Tools generator. A COPY of MAO.Terrain FieldLabBaseline.Height; tests/test_terrain_backends.gd compares every cell against the port so the copies cannot drift apart silently.
## Site cell (x, y, z) lives at world voxel (x, y, z + Z_OFFSET) so that the
## 16-voxel Voxel Tools block seam falls at site z = 8, exactly where the
## hand-made sandbox has its chunk seam.
const Z_OFFSET := 8
const SIZE := Vector3i(16, 8, 16)

static func initial_height(x: int, z: int) -> int:
	var h := 2
	if x >= 3 and x <= 12 and z >= 3 and z <= 10: h = 4
	if x >= 5 and x <= 10 and z >= 5 and z <= 8: h = 5
	return h

func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE

func _generate_block(out: VoxelBuffer, origin: Vector3i, _lod: int) -> void:
	var s := out.get_size()
	out.fill(0, VoxelBuffer.CHANNEL_TYPE)
	for lx in s.x:
		for lz in s.z:
			var x := origin.x + lx
			var z := origin.z + lz - Z_OFFSET
			if x < 0 or x >= SIZE.x or z < 0 or z >= SIZE.z: continue
			var top := mini(initial_height(x, z) - origin.y, s.y)
			if top > 0:
				out.fill_area(1, Vector3i(lx, 0, lz), Vector3i(lx + 1, top, lz + 1), VoxelBuffer.CHANNEL_TYPE)
