extends VoxelGeneratorScript
## The "field-lab-v1" ridge as a Voxel Tools generator. The height table is generated from contracts/terrain/baseline-field-lab-v1.json (which MAO.Terrain FieldLabBaseline generates); tools/terrain/check_baseline.py fails CI if it drifts, and tests/test_terrain_backends.gd compares every cell against the port.
## Site cell (x, y, z) lives at world voxel (x, y, z + Z_OFFSET) so that the
## 16-voxel Voxel Tools block seam falls at site z = 8, exactly where the
## hand-made sandbox has its chunk seam.
const Z_OFFSET := 8
const SIZE := Vector3i(16, 8, 16)

# BEGIN GENERATED baseline-field-lab-v1 (tools/terrain/check_baseline.py --update; source contracts/terrain/baseline-field-lab-v1.json; do not edit)
const SITE_X := 16
const SITE_Y := 8
const SITE_Z := 16
## Column height at (x, z) is HEIGHTS[x * SITE_Z + z]; a cell is solid when y < height.
const HEIGHTS: Array[int] = [
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 5, 5, 5, 5, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 2, 2, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
]
# END GENERATED


## Height of the column at site (x, z); 0 outside the site. Reads the generated table above.
static func initial_height(x: int, z: int) -> int:
	if x < 0 or x >= SITE_X or z < 0 or z >= SITE_Z: return 0
	return HEIGHTS[x * SITE_Z + z]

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
