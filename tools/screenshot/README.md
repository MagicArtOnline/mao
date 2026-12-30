# Screenshot tool

Renders the World Lab to PNG files so a change to how it looks can be seen and reviewed.

```sh
dotnet build game/MAO.WorldLab.csproj                       # Debug, once
godot-mono --headless --path game --import                  # once
tools/screenshot/run.sh [OUT_DIR]                           # default: tools/screenshot/out (git-ignored)
SHOT_ONLY=lab_idle,wb_empty tools/screenshot/run.sh         # a subset
SHOT_SIZE=1920x1080 tools/screenshot/run.sh                 # another window size (default 1280x720)
SHOT_LIMIT=300 tools/screenshot/run.sh                     # stop after so many seconds (default 900): the engine sometimes does not end
```

`SHOT_RENDERER=forward_plus` uses Godot's Forward+ renderer on software Vulkan (lavapipe; Ubuntu: `apt-get install
mesa-vulkan-drivers`); the default is `compatibility`. The tool prints the renderer that really ran and exits with 3 when it
is not the one asked for, because Godot falls back to OpenGL without failing.

The lab runs on a fixed clock of 60 steps a second and is drawn only in the last frames before each picture, so waiting costs
little on a software renderer.

Needs `xvfb-run` and Mesa software OpenGL (Ubuntu: `apt-get install xvfb libgl1-mesa-dri libglx-mesa0`) plus the .NET
Godot build (`godot-mono` on `PATH`, or `GODOT_MONO`). It uses no network and downloads nothing. It takes one to a few minutes, depending on the machine.

Every registered look (see [docs/LOOKS.md](../../docs/LOOKS.md)) is rendered in turn into `OUT/<look>/<state>.png`, and
`OUT/side_by_side/<state>.png` puts them next to each other. `SHOT_LOOKS=toon_soft` renders only one. The last frame of each
look prints `RENDERINFO` with its draw calls and primitives (software renderer numbers, shadow passes included).

## States

| File | What it shows |
|---|---|
| `lab_idle` | the lab at spawn |
| `lab_aimed` | looking at the amber stone, in reach |
| `lab_heat` | after a heat cast on amber, a few seconds later |
| `lab_inspect` | the closer look at the heated amber stone |
| `lab_push` | just after a push on slate |
| `lab_refused` | the same cast from out of reach: the gauge and crosshair react, a message says why |
| `lab_carve` | terrain carved with tool 4, material count beside the slots |
| `lab_help` | the controls page (F1) |
| `lab_debug` | the debug overlay (F3) |
| `wb_empty` | the spell workbench open, empty document |
| `wb_keepwarm` | the keep-warm example loaded and valid |
| `wb_wires` | keyboard focus on a step deep in that graph, its connections lifted |
| `wb_dropdown` | the list of steps that can feed an input |
| `wb_cast_trace` | after Cast and three beat steps, trace visible |
| `wb_refused` | a cast refused (a heat node with unwired inputs), with its reason |
| `title` | the title screen of the game (`shell/`) |
| `loading` | the loading screen, part of the way |
| `pause` | the game menu over the standing world |
| `settings` | the first page of the settings |

`SHOT_PAGES=1` adds the other pages of the shell (more settings, controls, credits, a question) when one of its four states is asked for.
`SHOT_DRIVER=items` shows things, tools and the tool wheel in play, `SHOT_DRIVER=screens` the game screen with the bag, and
`SHOT_DRIVER=item_icons` with `game/ui/items` as the folder makes the pictures of the things themselves.
`SHOT_DRIVER=shell_art` makes the title picture, the boot picture and the icon themselves (see `shell_art.gd`).

## How states are reached

`driver.gd` only uses the game's public paths: input events pushed into the viewport (mouse motion to look, left
click to cast, actions by name from `scripts/controls.gd`), the workbench's own controls (the signals its buttons emit,
as `tests/test_spell_workbench.gd` does) and public lab fields to read positions. It never writes model, terrain or body
state directly.

## Mana from the world

`SHOT_DRIVER=mana tools/screenshot/run.sh` sits the player down in the meadow and at each strong place and shows the gauge empty and
after training (`mana.gd` lists the names for `SHOT_ONLY`). Use `SHOT_LOOKS`, `SHOT_SIZE`, `SHOT_RENDERER` and `MAO_TIME_OF_DAY` as elsewhere.

## The open land

`MAO_LAND=open SHOT_DRIVER=land SHOT_RENDERER=forward_plus tools/screenshot/run.sh` renders the land around the lab: each direction, 200 m,
1 km and 3 km out, each region, and a flight. `MAO_LAND=closed` renders the start views without it. The normal states use whatever `MAO_LAND` says.

## Names and the closer look

`SHOT_DRIVER=focus` renders things before and while they are read, steps of the wave, a hot thing, a thing out of reach, calm effects and the
dug tunnel; `focus.gd` has the names for `SHOT_ONLY`. `MAO_TIME_OF_DAY=morning` changes the light, `SHOT_VIEW=third` looks over the shoulder.

## The character and third person

`SHOT_DRIVER=motion` renders the character's moves as strips of twelve pictures, from the side and from behind, or as frames for a video; the
choices are at the top of `motion.gd`.

`SHOT_DRIVER=traveller SHOT_ONLY=stand@front,run@side,happy@face34@dusk tools/screenshot/run.sh` renders the character alone on a plain floor as
one sheet: pose or mood, view and light. The names are in [traveller.gd](traveller.gd).

`SHOT_DRIVER=view tools/screenshot/run.sh` renders what the player sees in third person: poses, casts, near a wall, in a tunnel. A name like
`run@side` (or `front`, `back`, `quarter`, degrees) shows the character from another camera, `run@strip` eight moments of it.
`SHOT_TIME=morning` or `dusk` sets the light. The names are in [view.gd](view.gd).

## What it does not prove

This is software rendering (Mesa llvmpipe or lavapipe), not a real GPU. Colours, shadow filtering, antialiasing, text hinting and
performance can differ on real hardware and on Windows. "Wall time" in the driver is frames on a slow software
renderer, so physics may settle slightly differently from a real run. The PNGs are for looking at, not for pixel
comparison, and are never committed. The CI job `screenshots.yml` runs the tool and uploads one artifact for each renderer and look; it is
not a required check.
