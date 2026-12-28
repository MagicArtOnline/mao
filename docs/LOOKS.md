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
| `toon_soft` (default) | Soft pastel, cel-shaded with rim light and inverted-hull outlines. Smooth rolling ground, puffy trees, swaying flowers and tufts, gradient sky with puffy clouds, rounded props, glowing motes, a plum tint in the interface. All drawn by code. |
| `voxel_placeholder` | Blocky stand-in: procedural pixel textures, textured cubes with face shading and corner AO, blocky scenery, voxel props, blocky sun and clouds, square-cornered interface with coarse grain. |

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
| `push_burst(host, at, direction, strength)` | optional: the look's own extra answer to a push (grass that bends); the shared effect is drawn anyway. An override takes all four parameters |
| `fx_tokens()`, `ground_tint(at)`, `build_fx()` | optional: the spell effects, see below |
| `ui_tokens()` | the interface tokens for this look: a changed copy of `game/ui/ui_tokens.gd` (see below) |

Rules for a look: no state changes, no game rules, no network, no file loads outside the project, no asset that has a
licence. Keep draw calls low (the project uses the Compatibility renderer, OpenGL 3.3): batch into a few meshes per chunk,
use `MultiMesh` for repeated scenery, never one node per block or blade.

## Spell effects (`game/look/fx/`)

There is **one** set of spell effects, shared by every look. `build_fx()` returns `spell_fx.gd`; the lab adds it to the scene and
hands it plain events. A look tunes it with two hooks and needs neither:

| Hook | Default | What a look does with it |
|---|---|---|
| `fx_tokens()` | a new `fx_tokens.gd` | returns its own copy with other colours, strand width, halo, light energy or dust amount |
| `ground_tint(at)` | the `dust` token | returns the colour of loose ground at a world position; a push lifts dust of that colour |
| `build_fx()` | the shared node | replaces the effects as a whole; keep `play`, `set_waits`, `shown_temperature`, `clear` and `limiter` |

**What is shown comes from results.** `game/scripts/spell_events.gd` turns committed result rows and readings into events
(`kind`, `status`, places, `direction`, `energy`, `impulse`, `cost`, `beat`, `reason`). The lab calls it after the commit, so an
effect may lag a result and never leads one: `shown_temperature` even holds a stone's old glow until the mana has reached it. A
refusal carries only a reason the safe trace also tells (`mana`, `contact`, otherwise nothing), and a reading never carries what it
read. Pending waits are state, read through `MagicBridge.Waits()`: after a load the rings are there and no burst is played.

| Effect | Reads as |
|---|---|
| heat | 2 to 5 thin violet strands from the hand; they turn to heat at the contact, which opens into a patch, embers and warm air. The lasting glow of the material stays with the look's `apply_heat` |
| push | a flat wedge along the force and dust of the ground; dust also slides back past the caster. No light of its own |
| refused | the strand stops short, turns grey and drops: broken into pieces (not enough mana), split open at the end (out of contact), or cut off flat (anything else). The target is not touched |
| reading | an open bracket that closes once, and a thread back to the hand; it stays open when nothing could be read |
| waiting | a ring beside the target, one notch for each beat left, one dot for each repeat left |

Limits, held by `tests/test_fx.gd`: every node is made once and reused; at most 4 lights, without shadows; 1500 particles in all; size
grows with energy and impulse on a compressed curve; one bright pulse a second for all effects together (`flash_limiter.gd`), and none
with "reduce flashes" (F4, `MAO_REDUCE_FLASHES=1`, or the project setting `mao/fx/reduce_flashes`). The same seed, events and steps
give the same picture. The shaders use nothing that only one renderer has; outside Compatibility the strands are also a little
brighter than white (`hdr_gain`), so that a look with glow picks them up.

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
| `hud.gd` | puts the HUD together; the lab hands it state, it reads no model |
| `mana_gauge.gd`, `spell_slot.gd`, `reticle.gd`, `name_tag.gd`, `toast_stack.gd`, `key_prompts.gd`, `key_cap.gd`, `help_panel.gd`, `debug_overlay.gd` | the HUD's parts |
| `step_book.gd`, `spell_card.gd`, `spell_board.gd`, `trace_timeline.gd` | the workbench's parts |

Rules for the interface: every word comes from `game/scripts/workbench_text.gd`; meaning is never shown by colour alone (an
icon, a shape or a word goes with it); nothing is shown that the model or the lab does not provide, so a slot is dimmed only
when the lab's own data proves the action cannot work. The lettering is Godot's built-in font with adjusted weight and
spacing; no font file is shipped.

## Adding a third look

1. Copy `game/look/toon_soft.gd` (or `voxel_placeholder.gd`) to `game/look/<name>.gd` and change what it draws.
2. List it in `LOOKS` in `game/look/look_registry.gd`.
3. Run `tests/test_looks.gd` (every registered look must build every item above and return non-empty visuals) and
   `tools/screenshot/run.sh` to see it next to the others.

`tools/screenshot/` renders every registered look for each state, one folder per look plus `side_by_side/`.
