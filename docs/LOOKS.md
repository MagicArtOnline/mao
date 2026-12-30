# Looks: how the lab is drawn, and how to add another

Everything the player **sees** in the World Lab goes through one object, the active **look** (`game/look/`). The game
logic, the magic bridge, the Terrain port and the world scripts never name a concrete look: they ask the registry. A look
only *reads* state it is handed (a solidity function, a temperature, a mana number) and returns or adds visuals. It never
changes state and never decides a rule, so swapping looks cannot change behaviour, saves or tests.

The default, `station`, follows the approved visual direction (D151): simplified, designed shapes under believable light, a quiet
world in which fire, heat and magic are the only strong colours, and no drawn outlines. The two older looks are placeholders,
kept to prove that a look can be swapped.

## Choosing a look

One name decides, first match wins: `LookRegistry.forced` (tests, the screenshot tool), the environment variable
`MAO_LOOK`, the project setting `mao/look/name`, then `DEFAULT` in `game/look/look_registry.gd`. An unknown name falls back
to the default with a warning.

| Name | What it is |
|---|---|
| `station` (default) | A measuring station: crooked hut, tall instrument mast, campfire, stream with reeds, split rock, a hazy ridge. Real light and shadow, worn earth where you dig, heat glowing in the cracks of a stone, dusk and clear morning. See below. |
| `toon_soft` | Soft pastel, cel-shaded with rim light and inverted-hull outlines. Smooth rolling ground, puffy trees, swaying flowers and tufts, gradient sky with puffy clouds, rounded props, glowing motes, a plum tint in the interface. All drawn by code. |
| `voxel_placeholder` | Blocky stand-in: procedural pixel textures, textured cubes with face shading and corner AO, blocky scenery, voxel props, blocky sun and clouds, square-cornered interface with coarse grain. |

None uses a downloaded asset or a texture file.

## The contract (`game/look/look.gd`)

A look extends `look.gd` and implements:

| Method | Must do |
|---|---|
| `id()`, `title()` | its registry name and a one-line description |
| `build_environment(host, camera_node)` | add sky, sun light, fog and environment; return `{"sun", "nodes"}` |
| `build_ground(host)` | add the floor look and the decorative landscape (never editable, never saved); return `{"nodes", "stats"}` |
| `ground_steps(host)` | optional: the same work as `build_ground` in pieces, so the loading screen keeps moving |
| `site_chunk(solid, x0, x1, z0, z1, size_y, original)` | turn the cells of one chunk of the editable site into `{"mesh", "faces"}`. What is seen is what is touched: the mesh is also the collision. It may follow the cell faces or round them, but every solid cell stays visible and solid, every empty cell stays open, and the surface stays within `CellPick.REACH` of the cells. Optional: `"shapes"`, the same surface as ready collision shapes, and `"dressing"`, a node of loose things without colliders. `original`, when valid, tells whether a cell was solid before any edit |
| `site_margin()` | optional: how many cells away an edit can still change the surface (default 1); chunks that near are built again |
| `prepare_site(solid, chunks, size_y, original)` | optional: told which chunks are about to be built, so a look can work on them side by side |
| `has_own_ground()` | optional: true when the look brings its own site surface; the lab then picks the terrain view that shows it |
| `build_prop(body, id, size)` | add the visuals of one lab body (`game/scripts/lab_objects.gd`) under its physics body, which already has its shapes and the meta `material`; return a handle. For an id it has no drawing for, a look can use `plain_props.gd`, smooth stand-ins made from the shapes |
| `apply_heat(handle, body, temperature, band)` | show heat; `band` is `cool`, `warm` or `hot`; called every physics frame |
| `push_burst(host, at, direction, strength)` | optional: the look's own extra answer to a push (grass that bends); the shared effect is drawn anyway. An override takes all four parameters |
| `fx_tokens()`, `ground_tint(at)`, `build_fx()` | optional: the spell effects, see below |
| `place_material(kind)` | optional: the look's own material for the scenery of the strong places (`wood`, `leaf` and so on, see `look/strong_places.gd`); null takes the plain one |
| `watch_site(solid, size, corner)`, `site_changed(cells)` | optional: read the cells of the editable site once, then hear which changed, whatever backend draws them; for what a look works out besides the mesh, such as light |
| `cell_material()` | optional: what a backend that draws plain cells itself draws them with |
| `dress_land(around)`, `own_ground()`, `show_site(here)` | optional: an object that dresses the streamed land around the lab (`game/land/ILandDress.cs`); the rectangle the look still draws itself; hear when the lab itself is out of view. Without `dress_land()` the look keeps its closed scenery |
| `dress_character(give)` | optional: the player's character stands in this look's light. `give(values)` hands shader values to all its materials (`sky_known`, `sky_cells`, `sky_corner`) |
| `ui_tokens()` | the interface tokens for this look: a changed copy of `game/ui/ui_tokens.gd` (see below) |
| `times_of_day()`, `time_of_day()`, `set_time_of_day(time)` | optional: the times this look can show, the first is its default |

Rules for a look: no state changes, no game rules, no network, no file loads outside the project, no asset that has a
licence. A look must work in both renderers: the prototype starts in Forward+ and falls back to Compatibility (OpenGL 3.3)
when Vulkan is missing. That is a prototype setting, not a decision about the final renderer. Keep draw calls low: batch into a few meshes per chunk,
use `MultiMesh` for repeated scenery, never one node per block or blade.

## The station (`game/look/station.gd` and `game/look/station/`)

| File | What it is |
|---|---|
| `land.gd` | heights, ground cover, stream and ridge, in square patches. The lab floor stays exactly flat |
| `regions.gd`, `land_dress.gd`, `LandDress.cs`, `shaders/land*.gdshader` | the streamed land: `regions.gd` holds one table row per region and per ground material; a new region is mostly a new row |
| `buildings.gd`, `camp.gd`, `plants.gd` | hut and mast; fire, split rock and gravel; trees and grass. `piece.gd` is what they share |
| `earth.gd`, `SmoothEarth.cs` | the editable site: one smooth surface over the solid cells, and the grass, clods, stones and roots on it |
| `stones.gd` | the amber and slate stones, the bench, and heat |
| `objects.gd` | the other things a spell can act on: crates, casks, logs, buckets, sack, jar, loose stones, lantern and its post, bridge, fences, firewood, instruments, half-buried rocks. Things of a kind share one mesh. The hut, the mast, the fire place, the split rock and the pot stay where `buildings.gd` and `camp.gd` draw them; only their heat is added here |
| `daylight.gd` | sky, sun, air and the times of day, for both renderers |
| `sky_light.gd`, `SkyCells.cs` | how much sky reaches dug and closed places, see below |
| `paint.gd`, `mesh_kit.gd`, `shaders/` | materials, noise and particles; procedural geometry |

**Time of day.** `dusk` (default) or `morning`. The environment variable `MAO_TIME_OF_DAY` decides, then the project setting
`mao/look/time_of_day`; in the lab, T changes it. It is only a picture: it is not saved and no rule reads it.

**Wind.** One constant, `WIND` in `paint.gd`, drives grass, leaves, streamers, flames and smoke.

**Digging.** The cells are the only truth; saves, rules and the Terrain port know nothing of the surface. `SmoothEarth.cs` makes it
(surface nets, four points to a cell edge). Ground nobody has touched is an eased height map of the columns, so the site reads as a
grown bank. Near an edit it gives way to averages of the cells themselves: hollows are scooped, roofs are rounded, fill is a heap.
A small lump or gap is guaranteed at the middle of every cell, so a lone cell or a thin wall never vanishes and a hole never closes.
The surface is the same for the eye and for the hand. Because it no longer follows the cell faces, `scripts/cell_pick.gd` finds the cell
a touch means, and the target is marked by a soft ring on the ground. Chunks that an edit reaches (up to two cells away, four chunks at most) are
worked out side by side, and only the pieces of collision that moved are made again. Turf, brown earth with a pale clay band, and
stone follow the depth under the original surface; a fresh cut is darker, put-back fill is loose and crumbly.
At the edge of the site the surrounding ground cannot be dug.

**Land in patches.** Height, cover, meadow and forest at a place come from the place and fixed seeds alone (`land.gd`: `cover`, `heights`,
`patch`; `plants.gd`: `meadow_rows`, `forest_rows`), so any square can be built at any time, in any order, with the same result.

**Budget.** At most 2.5 million primitives and about 400 draw calls in the start view, shadow passes included. Grass comes in a near and a far
layer whose blades shrink into the ground before their tile is left out; conifers have three levels of detail; small and flat things
throw no shadow; timber and iron of the camp are one mesh each. `tests/test_looks.gd` holds a bound on what the nodes ask for.

**Heat.** Only the band (`cool`, `warm`, `hot`) reaches the picture, never the number. The surface answers as its material does: stone glows in
cracks, wood chars from the touch outwards with embers along the edge, iron goes deep red and orange on the heated side, clay darkens with a faint
glow, cloth scorches brown and black with a thin smouldering line. The two test stones do it in their own shader; the bench and the bodies of
`objects.gd` wear a second skin over the same mesh (`heat_skin.gdshader`), present only while
the thing is warm, so all of them can share a few materials. Nothing solid that stands or lies in the clearing is mere scenery: it is a body
in `lab_objects.gd` or part of one. Trees, bushes, grass and the stream's gravel take no spell yet.

**Renderers.** The look asks which renderer is really running (`daylight.gd`, `full_quality()`), because Godot can fall back without
failing. Forward+ gets volumetric fog, mist over the stream, ambient occlusion, contact shadows, reflections,
temporal anti-aliasing and more grass; Compatibility gets the same scene with plain fog. Compatibility lights colours as they are stored, so
shaders write colours through `lin()` (`shaders/color.gdshaderinc`). Neither uses
SDFGI, see below.

**Light in dug places.** `sky_light.gd` works out how much open sky each place in the editable site sees, from the cells alone (through
the Terrain port, so it is the same for every backend and does not depend on the drawn mesh). Shaders read it by world position and
weaken ambient light and the sky fill with it, never the sun, fires, hot stones or spells. An edit works out only what it can
reach and fades in over 0.3 s. A material that can stand in the site includes `shaders/sky_lit.gdshaderinc`, sets `lit_sky` and
`lit_specular`, and multiplies its `AO` by `sky_ambient(sky)`. Dust and vapour of the spells use `fx/matter_light.gdshaderinc`; the look hands them the texture with `give()`. Limits: the light has no colour and no bounce, outside the site it is always full
sky, and the shared spell dust does not read it. SDFGI was tried instead and dropped: left alone it keeps lighting a hole as if the
earth were still there, and restarting it after an edit cost a 52 ms frame on an RTX 3050.

**Colour rule.** Without fire, heat or magic in view, at most 1% of the pixels are above OKLCH chroma 0.13, the median is at most 0.09, and
the darkest 5% stay at OKLab lightness 0.20 or more. `python3 tools/look/colour_rule.py SHOT.png` measures screenshots.

## Spell effects (`game/look/fx/`)

There is **one** set of spell effects, shared by every look. `build_fx()` returns `spell_fx.gd`; the lab adds it to the scene and
hands it plain events. A look tunes it with two hooks and needs neither:

| Hook | Default | What a look does with it |
|---|---|---|
| `fx_tokens()` | a new `fx_tokens.gd` | returns its own copy with other colours, stream width, cover, light energy or dust amount |
| `ground_tint(at)` | the `dust` token | returns the colour of loose ground at a world position; a push lifts dust of that colour |
| `build_fx()` | the shared node | replaces the effects as a whole; keep `play`, `set_waits`, `shown_temperature`, `show_band`, `clear`, `limiter`, `feel` and `box_of` |

**What is shown comes from results.** `game/scripts/spell_events.gd` turns committed result rows and readings into events
(`kind`, `status`, places, `direction`, `energy`, `impulse`, `cost`, `band`, `material`, `beat`, `reason`). The lab calls it after the commit, so an
effect may lag a result and never leads one: `shown_temperature` even holds a stone's old glow until the mana has reached it. A
refusal carries only a reason the safe trace also tells (`mana`, `contact`, otherwise nothing), and a reading never carries what it
read. Pending waits are state, read through `MagicBridge.Waits()`: after a load the rings are there and no burst is played.

| Effect | Reads as |
|---|---|
| heat | mana gathers at the hand as a small body of light, crosses as one torn stream that turns to fire, and lands: a bright core, sparks that arc, bounce and die, heat spreading in the surface, light on the surroundings. Three levels, see below |
| push | air is squeezed at the hand and leaves as a pressure front: it bends the view (Forward+) or shows as thin vapour (Compatibility), rolls the ground's dust ahead of it, lays the grass down and thumps dust and chips out of the object. The view kicks a little. No light of its own |
| hot things | flames, embers, smoke, wavering air and a flickering light on whatever is in the band "hot" now (`blaze.gd`, at most four, two of them with a light) |
| refused | the mana stops short, turns grey and drops: broken into pieces (not enough mana), frayed open (out of contact), or cut off flat (anything else). A grey breath and a few dull specks at the point aimed at; never light, glow or a front |
| reading | one soft pale band passes over the thing and a few motes return to the hand; when nothing could be read, only a grey breath |
| waiting | a ring beside the target, one notch for each beat left, one dot for each repeat left |

**Heat has three levels**, chosen by the coarse band the target has *after* the commit (the one the glow and RMB already show) and scaled
by the committed energy: cool is a warm glow and a few sparks; warm a larger burst, more glow and steam; hot a fireball, many sparks and
smoke, after which the thing burns. `materials.gd` says how a material answers (body meta `"material"`: stone, wood, metal, clay, cloth;
anything else counts as stone): stone cracks and sparks, wood chars and flames, metal glows cleanly without flames, clay steams, cloth smoulders. The
fire of a small thing is small; a long or fixed thing burns only where it was touched. A look that draws the char itself sets `char_amount` to 0.

**Flames are only a picture of the band "hot".** There is no burning rule: nothing is used up, nothing catches fire from it, and the fire
dies down when the band does. After a load a hot thing burns again without a burst.

The parts: `fx_stage.gd` (fixed node pools, the clock, sparks and dust), `heat_fx.gd`, `push_fx.gd`, `blaze.gd`, `camera_feel.gd` (moves only
the lens, never the aim) and `spell_fx.gd` (the node the lab talks to, refusals, readings, rings). A push follows the line from the ground under the caster to the ground under the object, and its dust does not climb walls. It tells plants about its front
through two shader globals, `mao_blow` and `mao_blow_way`, read in the station's `wind.gdshaderinc`.

Limits, held by `tests/test_fx.gd`: every node is made once and reused; at most 4 lights, without shadows; 1500 particles in all; size
grows with energy and impulse on a compressed curve; one bright pulse a second for all effects together (`flash_limiter.gd`), and none
with "reduce flashes", which also stops the kick, the zoom and the flicker (F4, `MAO_REDUCE_FLASHES=1`, or the project setting `mao/fx/reduce_flashes`). The same seed, events and steps
give the same picture. Bending the view needs Forward+; Compatibility draws the same effects without it. Outside Compatibility light is also a little
brighter than white (`hdr_gain`), so that a look with glow picks them up.

## Strong places and incoming mana

`game/look/strong_places.gd` builds the strong places for every look: the white stain with the shard, and the old tree with veins in its roots. Their
shaders are in `game/look/places/`. They are lab scenery with colliders, outside every save, and each has one light without shadow that swells slowly.
`fx/mana_flow.gd` draws mana on its way to a seated player: at most 18 threads (`fx/thread.gdshader`) and a few motes from the shared pool. Nobody seated, a
few motes drift toward the nearest strong place, which is how it is found. Grass leans toward a seated player through the shader global
`mao_draw`, read in the station's `wind.gdshaderinc`. Nothing in it is quicker than a breath, and "reduce flashes" makes it fainter still.

## Looking closely (`game/look/reading/`)

While one thing is read, the world loses its colour and the thing keeps it. All looks share this. `grey_world.gd` runs it, `dead.gdshaderinc`
holds the grey, `scripts/focus_rules.gd` the times and strengths.

How it works: Godot copies the finished solid world before it draws anything see-through. `grey_world.gdshader` paints that copy back in
grey as one quad over the screen, with a wave measured in metres from the depth texture. Then the meshes of the thing are drawn once more
with the copy as it was (`read_surface.gdshader`), and the depth test cuts them to what is really visible. So the edge is the thing's own, also
behind grass, without a mask, a second view or a halo; both renderers do it, and nothing is drawn while nothing is read.

Ways not taken: the stencil buffer is marked experimental in Godot; a second viewport draws the scene twice and still has to find out
what hides the thing; compositor effects need Forward+ or Mobile; a saturation setting in every material touches every shader and every look.

What a look has to do:

- `item_surface(name)` may return its own material for a surface of the things one can carry (`look/item_view.gd` lists the names); null takes the plain one.
- `warm_item(body, meshes, size)` shows a carried thing's warmth; the default shows nothing.
- `parts_of(id, body)` returns the meshes that show a body. The default is every mesh under it; a look that draws a body elsewhere overrides it.
- Solid things must be solid to Godot: a shader that writes `ALPHA` is drawn after the copy, keeps its colour and cannot be read.
- See-through shaders ask for their own colour: `#include "res://look/reading/dead.gdshaderinc"` and wrap the result in
  `drained(colour, keep)`; `MAGIC_KEEP` for magic, whose traces stay faintly visible, `0.0` for everything else. A big see-through
  surface that is lit gets colour back from the light; `places/frost.gdshader` shows how it takes its brightness from the picture behind it instead.

Colour is never the only sign: the world is darker too, the thing is lit, the number of rings says the warmth, and lines lead to it. The view
leans in only a little, and with "reduce flashes" it does not move and the whole picture changes slowly at once.

## The interface (`game/ui/`)

There is **one** HUD and one workbench, shared by every look. A look does not draw them; it only returns tokens, and
everything is drawn from those: colours (ink plates, paper cards, brass lines, mana, meaning, step categories), corner
radius, line width, icon stroke, and the strength and size of the paper grain. The defaults are a "field journal": dark ink
plates with a brass hairline over the world, paper cards on the workbench. It is a placeholder style, not an art decision.

| File | What it is |
|---|---|
| `ui_tokens.gd` | the tokens and their defaults |
| `theme_builder.gd` | builds the one Godot `Theme` from tokens, on ink or on paper, with its label and button roles |
| `plate_style.gd` | the shared surface: fill, soft shadow, grain, hairline, corner ticks |
| `icons.gd` | every icon, written as SVG in this project and rasterised by the engine |
| `inspect_panel.gd`, `warmth_scale.gd` | the closer look: the panel beside the object, its lines to the parts it speaks of, and the three steps of warmth. `scripts/inspect.gd` runs it; the grey world is `look/reading/` |
| `hud.gd` | puts the HUD together; the lab hands it state, it reads no model |
| `breath_guide.gd`, `calm_veil.gdshader`, `mana_gauge.gd`, `level_ring.gd`, `finding_notes.gd`, `title_card.gd`, `spell_slot.gd`, `reticle.gd`, `name_tag.gd`, `toast_stack.gd`, `key_prompts.gd`, `key_cap.gd`, `help_panel.gd`, `debug_overlay.gd` | the HUD's parts |
| `step_book.gd`, `spell_card.gd`, `spell_board.gd`, `trace_timeline.gd` | the workbench's parts |

In play the display keeps to the two lower corners (level and mana left, the slots right) and the upper edge: in third person the figure
stands in the middle and nothing lies on it. The full-screen pages over the held world are `game/screens/` ([its README](../game/screens/README.md)).

Rules for the interface: every word comes from `game/scripts/workbench_text.gd` (names of things from `lab_objects.gd`); meaning is never shown by colour alone (an
icon, a shape or a word goes with it); nothing is shown that the model or the lab does not provide, so a slot is dimmed only
when the lab's own data proves the action cannot work. The lettering is Godot's built-in font with adjusted weight and
spacing; titles and large numbers are set in Seshat (CC0, `game/ui/fonts/SOURCES.md`).

## Adding another look

1. Copy `game/look/toon_soft.gd` (or `voxel_placeholder.gd`) to `game/look/<name>.gd` and change what it draws.
2. List it in `LOOKS` in `game/look/look_registry.gd`.
3. Run `tests/test_looks.gd` (every registered look must build every item above and return non-empty visuals) and
   `tools/screenshot/run.sh` to see it next to the others.

`tools/screenshot/` renders every registered look for each state, one folder per look plus `side_by_side/`.
