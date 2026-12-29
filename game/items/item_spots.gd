extends RefCounted
## Where the things of an untouched lab lie, by the ids of MAO.Core StartingThings: seen from above (x, z) and turned about the vertical.
## The ground says how high. They lie where such things would: stones by the rocks, slate where the split rock sheds it, branches under
## the trees, clay on the bank of the stream, splinters by the shard. Every place is a lab value.
const ROWS := {
	"wild_stone_1": [1.7, 3.1, 0.4], "wild_stone_2": [-2.3, 3.9, 1.9], "wild_stone_3": [6.7, -1.3, 2.7], "wild_stone_4": [-8.9, 5.7, 0.9], "wild_stone_5": [11.3, 2.2, 3.6], "wild_stone_6": [5.7, -20.7, 5.0],
	"wild_slate_1": [-9.9, -10.7, 0.5], "wild_slate_2": [-10.4, -9.4, 2.2], "wild_slate_3": [-12.6, -9.3, 4.0], "wild_slate_4": [-9.0, -11.6, 5.2],
	"wild_branch_1": [-3.3, 5.0, 0.6], "wild_branch_2": [-6.6, 10.4, 2.5], "wild_branch_3": [-9.8, 10.6, 1.2], "wild_branch_4": [-6.9, 13.9, 4.1], "wild_branch_5": [9.3, -10.9, 0.2], "wild_branch_6": [11.6, -6.5, 3.0],
	"wild_herb_1": [-5.9, 7.2, 0.0], "wild_herb_2": [-5.6, 12.3, 1.0], "wild_herb_3": [-10.6, 11.6, 2.0], "wild_herb_4": [-9.7, -6.3, 3.0], "wild_herb_5": [8.7, 7.6, 4.0],
	"wild_clay_1": [-11.3, -0.9, 0.3], "wild_splinter_1": [-2.5, -28.7, 0.8],
}
## Where something goes whose place is not known: beside where the player starts.
const ELSEWHERE := Vector3(1.4, 0, 2.2)

static func at(id: String) -> Vector3:
	return Vector3(ROWS[id][0], 0, ROWS[id][1]) if ROWS.has(id) else ELSEWHERE + Vector3(0.4 * (absi(id.hash()) % 5), 0, 0.3 * (absi(id.hash()) % 3))

static func turn(id: String) -> float:
	return ROWS[id][2] if ROWS.has(id) else float(absi(id.hash()) % 628) * 0.01
