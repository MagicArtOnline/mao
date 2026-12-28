# Looks: how the lab is drawn, and how to add another

Everything the player **sees** in the World Lab goes through one object, the active **look** (`game/look/`). The game
logic, the magic bridge, the Terrain port and the world scripts never name a concrete look: they ask the registry. A look
only *reads* state it is handed (a solidity function, a temperature, a mana number) and returns or adds visuals. It never
changes state and never decides a rule, so swapping looks cannot change behaviour, saves or tests.

Both looks here are **placeholders**. No art direction is decided; the long-term direction is the owner's call and is
recorded in the private plan repo, not here.

## Choosing a look

One name decides, first match wins: `LookRegistry.forced` (tests, the screenshot tool), the environment variable
`MAO_LOOK`, the project setting `mao/look/name`, then `DEFAULT` in `game/look/look_registry.gd`. An unknown name falls back
to the default with a warning.

| Name | What it is |
|---|---|
| `toon_soft` (default) | Soft pastel, cel-shaded with rim light and inverted-hull outlines. Smooth rolling ground, puffy trees, swaying flowers and tufts, gradient sky with puffy clouds, rounded props, glowing motes, a light HUD. All drawn by code. |
| `voxel_placeholder` | Blocky stand-in: procedural pixel textures, textured cubes with face shading and corner AO, blocky scenery, voxel props, blocky sun and clouds, a pixel HUD. |

Neither uses a downloaded asset or a texture file.

## The contract (`game/look/look.gd`)

A look extends `look.gd` and implements:

| Method | Must do |
|---|---|
| `id()`, `title()` | its registry name and a one-line description |
| `build_environment(host, camera_node)` | add sky, sun light, fog and environment; return `{"sun", "nodes"}` |
| `build_ground(host)` | add the floor look and the decorative landscape (never editable, never saved); return `{"nodes", "stats"}` |
| `site_chunk(solid, x0, x1, z0, z1, size_y)` | turn the cells of one chunk of the editable site into `{"mesh", "faces"}`; the mesh follows the exposed cell faces because it is also the collision shape |
| `build_prop(body, id, size)` | add the visuals of `amber`, `slate` or `bench` under a physics body; return a handle |
| `apply_heat(handle, body, temperature, band)` | show heat; `band` is `cool`, `warm` or `hot`; called every physics frame |
| `push_burst(host, at)` | a short effect where a push happened |
| `style_label(label)` | style the small in-world name labels |
| `make_hud()` | a `Control` with `set_labels(PackedStringArray)` and `set_state(mana, max, slot, text)`; all words come from the text table |

Rules for a look: no state changes, no game rules, no network, no file loads outside the project, no asset that has a
licence. Keep draw calls low (the project uses the Compatibility renderer, OpenGL 3.3): batch into a few meshes per chunk,
use `MultiMesh` for repeated scenery, never one node per block or blade.

## Adding a third look

1. Copy `game/look/toon_soft.gd` (or `voxel_placeholder.gd`) to `game/look/<name>.gd` and change what it draws.
2. List it in `LOOKS` in `game/look/look_registry.gd`.
3. Run `tests/test_looks.gd` (every registered look must build every item above and return non-empty visuals) and
   `tools/screenshot/run.sh` to see it next to the others.

`tools/screenshot/` renders every registered look for each state, one folder per look plus `side_by_side/`.
