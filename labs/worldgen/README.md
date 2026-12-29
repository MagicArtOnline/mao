# worldgen

**An experiment, not a decision.** It tries one way to make an almost endless, diggable, natural-looking land: chunks computed
from a seed, a position and the generator version, with only the changes saved. It does not choose the terrain
representation. The game shows this land around the lab as an experiment (see [game/README.md](../../game/README.md)); no rule reads it.

- [`core/MAO.WorldGen`](../../core/MAO.WorldGen): the generator, in `core/` because the game uses it and nothing may depend on `labs/`. Plain C# (.NET 10), no engine types, no packages, no reference to other projects.
- `core/MAO.WorldGen.Checks`: the checks. Only this project references `MAO.Terrain`, to prove saved changes fit its delta format.
- `MAO.WorldGen.Preview` (here): writes maps, cuts, pictures from the ground and a ranked sheet of seeds.

```sh
python3 tools/worldgen.py                 # the checks (also part of tools/run_all.py and CI)
python3 tools/worldgen.py --rivers 24     # river survey over 24 seeds, near the start and near the edge
python3 tools/worldgen.py --walk 60       # which trail stops near the start can be reached on foot, over 60 seeds
python3 tools/worldgen.py --cost          # processor time per chunk on this machine
P="dotnet run --project labs/worldgen/MAO.WorldGen.Preview -c Release --"
$P out maps 16                            # 4 km: relief, regions, rivers, and a cut through caves
$P out views 16                           # pictures from the ground, drawn from the real chunk meshes
$P out seeds 1 24                         # candidate seeds side by side, best score first
```

## One world

A world is `new World(new WorldSpec(seed, halfSize, sites))` plus `World.GeneratorVersion`. An official map is one such spec
written down; a player's own map is another. `WorldSpec.EarthHalfSize` is 20,000 km from the centre to each edge.
`Spec.BaselineId` names the land; saved changes belong to exactly one name. Any change of the output needs a new
`GeneratorVersion`, and the golden fingerprints in the checks fail until it is raised.

Hand-made places are `Site`s: exact relief inside a radius, blended into the land around it, kept free of rivers, caves and
scatter. `Station` is the site of the lab in the game. Water is moved round them, so adding a site changes the land near it.

## What a game streamer calls

```csharp
// Which chunks to show, with detail levels and the neighbours that are one level coarser.
List<ChunkRequest> ChunkLayout.Around(double x, double y, double z, double viewDistance);

// One chunk. Any thread, any order. Throws OperationCanceledException when cancelled.
ChunkMesh World.Mesh(ChunkRequest request, Edits edits, CancellationToken cancel);

record struct ChunkId(int X, int Y, int Z, int Level);          // 32 cells a side, cell = 2^Level m, Level 0..5
record struct ChunkRequest(ChunkId Id, uint CoarserNeighbours);  // one bit per neighbour, ChunkLayout.Bit(dx, dy, dz)
record ChunkMesh(ChunkId Id,
    float[] Positions,       // x, y, z in metres from the chunk's own corner
    float[] Normals,         // x, y, z
    byte[] Materials,        // 8 weights per vertex in the order of enum Material, sum about 255
    int[] Indices,           // triangles, clockwise seen from the open side
    float[] WaterPositions, int[] WaterIndices);

// Digging. Edits is immutable: a running job keeps the set it started with.
Edits Edits.With(World world, Cell cell, bool solid);
IEnumerable<ChunkId> Edits.Touched(Cell cell, int level);        // the chunks to request again

// Scattered things for one 32 m tile (tile-local x and z), and landmarks in a box.
List<Thing> World.Scatter(int tileX, int tileZ);
List<Landmark> World.Landmarks(double minX, double minZ, double maxX, double maxZ);

// Queries by place, for creatures, spells and maps.
Place World.At(double x, double z);      // height, water, slope, trail, regions, climate, mana, cover
double World.Height(double x, double z);
double World.Ground(double x, double z); // below overhangs
double World.Density(double x, double y, double z);
Material World.MaterialAt(double x, double y, double z);
```

A chunk's corner lies at `index * size + 0.5` metres on each axis. Keep the index as an integer and subtract the index of the
viewer's chunk before turning it into floats: positions are then exact at any distance, and the scene can stay near its own
origin. When a chunk's `CoarserNeighbours` changes, it has to be requested again. The caller limits how many jobs run and
which come first; the library starts no threads.

## How it works

**Same everywhere.** Own integer hash and gradient noise; positions use only `+ - * /`, `floor` and `sqrt`, which IEEE 754
rounds the same way on every machine. No `System.Random`, no `sin` or `pow`, no library vector maths in results. Caches only save time.

**Rivers from a bounded neighbourhood.** A lattice of points, about one per 256 m, each with a water level from the broad land
height. A point drains to its lowest lower neighbour or is a lake, so water never goes up. It becomes a river when 5 points
drain through it within 6 steps upstream; with "sources at most steps + 1" a river can never vanish on its way. Every tile
derives the same lattice from the same few kilometres, so borders cannot disagree. Valleys are cut to fit the water.
The price: rivers cannot know anything farther away, so there are no great rivers hundreds of kilometres long.

**Trails** join stops about 450 m apart as a tree towards the start. Each finds its way round steep ground and is graded to at
most 28 percent, with fords. Trails that meet or run side by side then share one level, the lowest that any trail point within
240 m allows at 50 percent, so none leaves a step for another.

**Ground.** Region weights, landforms, valleys and trails give a height; hollows in cliffs, tunnels and chambers then only take
ground away, down to 90 m. Below that it is solid and can still be dug.

**No cracks.** Marching tetrahedra. Towards a coarser neighbour the border samples are averaged and border vertices moved to
the coarser line's ends, so both sides have the same vertices. Flat ground is thinned out afterwards, never on a border.

**Changes** are single one-metre cells, solid or empty. Coarse levels sample only some cells, so a small hole is not seen from afar.

## What the river survey found

Failures found and fixed: river ends that missed the next piece by a rounding error, rivers that ended beside a lake moved
by a crater, trails that filled in a river below a cliff, and water that rose for a moment where a bend
led away from its lake (2 of 26,000 pieces, seen only with 24 seeds). What remains: where a crater presses two waters of different
level together, the drawn surface can rise by up to two metres over a few metres (about 1 place in 2000; the check allows 1 in 1000), and at
about 1 place in 300 water lies tilted against a bank that belongs to lower water beside it.

## Known limits

- Rivers on an even slope can run side by side, and all are small.
- Craters are round and rather alike. Hills are the largest region and the plainest.
- The level of detail drops fine shape, so far cliffs change a little when they come closer.
- Thin ledges on cliffs end in small jagged teeth, and far cliffs show the shape of their large triangles in the shading.
- Water is a still sheet; digging beside it does not let it flow.
- The seed scores count variety, walkable ground, water and sight lines. They sort the sheet and do not judge beauty.

## Open

What happens at the edge of the world, the size of a dug cell, which seed becomes the official map, and whether this approach
is used at all.
