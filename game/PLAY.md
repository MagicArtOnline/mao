# Play the MAO World Lab (Windows)

A small technical lab, not a game: a platform with stones and an editable ridge where
you cast two test spells (heat, push) and try two temporary terrain tools. See
[the game README](README.md) for what it is and what it is not.

## Download

1. Open the repository's **Actions** tab, pick the latest successful **Build lab**
   run on `main` and download the artifact `MAO-Lab-windows-x64`
   (kept 14 days); it contains `MAO-Lab-<commit>-windows-x64.zip`. Tagged releases named `lab-*` carry the same zip under **Releases**.
2. Unzip it anywhere (not inside a protected folder). Keep the folder together: the exe,
   `MAO-Lab.pck` and the `data_MAO.WorldLab_windows_x86_64` folder must stay side by side.

## Run

Double-click `MAO-Lab.exe`. Windows 10/11 x64, a graphics card with a Vulkan driver (the project uses
Godot's Forward+ renderer). Without Vulkan it falls back to OpenGL 3.3 with a plainer picture; to ask for that yourself, start it
with `MAO-Lab.exe --rendering-method gl_compatibility`. No .NET install is needed: the runtime is in the data folder.
The exe is **unsigned**, so SmartScreen may warn ("Windows protected your PC"): choose
*More info*, then *Run anyway* if you trust the source of the zip.
The land around the clearing is made while you walk or fly. If that is slow on your machine, choose **Closed** in Settings, World, or
start the lab with `MAO-Lab.exe -- --land=closed`.
`MAO-Lab.exe -- --play` skips the title and goes straight into a new world, `-- --continue` into the saved one.
Press F3: the debug overlay should name the magic core **CSharp**. If the magic model cannot load, the lab fails visibly
instead of falling back.

## Title, game menu, settings

The game starts at a title: **Continue** (when there is a save), **New world**, Settings, Controls, Credits and licences, Quit. A
loading screen shows what is really being done; you get control when the ground around you is there. **Esc** first closes what is open
(a closer look, the workbench, the F1 page) and then opens the game menu: Resume, Save, Load, Settings, Controls, Back to title, Quit. The world
stands still while the menu is open, and also when you switch to another window. The mouse is held only while you play. Leaving,
loading, or closing the window (Alt+F4 too) asks first when a cast or a dig since the last save would be lost; walking around does not count.

Every menu works with the arrow keys, Tab, Enter and Esc. Settings take effect while you change them and are kept in
`mao-settings.cfg` in the user data folder; delete that file to start over. The window can have any size from 960x540; its size,
place and screen are remembered. **Controls** lists every key; choose one to change it. A key that is taken is swapped.

**Sound** has a volume for everything, the world, magic and the interface, one sound for both ears, and a switch for the breath you hear
while you sit. Nothing is told by sound alone: whatever you hear can also be seen. There is no music yet.

| Quality | What it takes away from the full picture |
|---|---|
| High | Nothing: the look as it is made |
| Medium | Reflections in water; shorter shadows, the land ends sooner |
| Low | Also soft shading in corners, volumetric fog and the better edge smoothing; the land ends at 900 m |

If it is still slow, lower **Render scale** next: the text stays sharp.

## Controls

| Key | Action |
|---|---|
| WASD / mouse | Walk, look; looking up or down does not change where W walks |
| Space / Shift | Jump / run |
| F | Lab flight on or off: W goes where you look, Space rises, Ctrl sinks (a lab tool, not a spell) |
| C | Sit down and draw in mana; then hold it to breathe in, or just sit. Walking or jumping gets you up |
| Shift + V | First or third person; the game starts in third person (your choice is kept for the next start, not part of a save); works while running, V alone does nothing |
| X / mouse wheel | Third person: look over the other shoulder / closer or further |
| 1 / 2 / 3 | Heat / push / heat then push |
| Q / E | Toggle heat / push in the recipe; insertion order is execution order |
| G | Take what lies or grows in front of you |
| 4 / 5 | Take the spade in the hand to dig / to put earth back; then the left mouse button works with it. Also lab tools: both cost a little mana |
| Z (hold) | The tool wheel: empty hand, spade, lantern. Time runs slower meanwhile; a short press changes to the tool before |
| 6 / 7 | Throw or use what is in the two quick slots |
| B | The bag; Q and E change the section, Esc or B closes it |
| LMB / RMB | Execute selected action / look closely at the target (again to stop) |
| F5 / F9 | Save / load the integrated world |
| R | Reset the world (the existing save is kept) |
| Esc | End the closer look or close what is open, else open the game menu |
| F11 / Alt+Enter | Full screen or window |
| Tab | Open the spell workbench (see below) |
| I / K | Open the game screen at Character / Spells; Q and E change the section, Esc or the same key closes it |
| F1 | Show or hide the controls page (Esc closes it too) |
| F3 | Show or hide the debug overlay (off by default) |
| T | Change the time of day, dusk or clear morning (only the picture; not saved) |
| F4 | Reduce flashes: calmer spell effects, no camera kick or zoom, no wave when you look closely, on or off (kept for the next start, not part of a save) |

On screen: your level and the mana gauge at the lower left (the ring round the number fills with experience), and the five action slots at
the lower right (the light one is selected; a crossed-out one cannot
work right now, for example Fill with no material), the material count beside them while a terrain tool is selected, and
short messages above for what a cast did or why it was refused. The crosshair is a ring over a stone that is too far, and
brackets over one in reach. Look steadily at a thing for a moment and its name appears, with the keys that work on it; nothing else is
named, and nothing through a wall or from far away.

**Level and experience.** What you do for the first time teaches the most: heating, pushing or feeling a new material, entering a new land,
finding a strong place, coming to full calm. The same again gives half each time, soon nothing. A note at the side says what was new. Each level
makes the mana store larger; there is no last level, and no level opens or closes anything. **I** shows your figure (drag to turn it), the level,
what your store is made of and the list of what you found; **K** shows the spells with their price. Both are part of the save.

**Heat** lands harder the hotter the thing already is: a few sparks while it stays cool, a burst and steam when it is warm, a fireball when
it is hot; a hot thing keeps burning until it cools. The flames are only a picture of "hot": nothing is used up and nothing spreads. **Push** is a
pressure front that throws dust, bends the grass and kicks the view a little. A cast that is refused fizzles out in grey.

**Mana comes in from the world**, always and slowly: least while you walk, more when you stand still, most when you sit (C). In a strong
place it is far quicker. Two are near the start; follow the drifting lights, or look for what glows. The light that runs up the gauge
runs more often where more comes in. While you sit, breathe along with the circle by holding C as you breathe in and letting go as you breathe
out, at any calm pace of your own, or do nothing at all: both deepen the calm (the thin ring), breathing along only does it sooner. Once the ring
is full, sitting slowly makes the store itself a little larger, each time by less. Walking, jumping, casting or a shove gets you up; you
lose nothing by it but the calm. Looking closely (RMB) works while you sit. Nothing comes in while the game is closed. All rates are lab values.

**Looking closely (RMB)**: the colour runs out of the world in a wave that starts at the thing, and only the thing keeps it and shows its
finer detail. Rings mark the place you touched: one for cool, two for warm, three for hot, a broken one for unknown. A panel beside it
says what it is made of, how warm it felt (cool, warm or hot, never a number), when, and what is not known; thin lines lead to the parts it speaks of. It is one reading, not a live gauge: look again for a new one. A thing out of
reach is "unknown", with the reason. It ends on RMB, a cast, Esc, walking or turning away, and the
colour flows back. Only the picture is grey: the world does not stop.

The keys are actions defined in one table, `scripts/controls.gd` (see **Input actions** below).

Walk toward the stones on the platform and aim within reach. Heat, push and read also work on everything else that stands or
lies around: crates, casks, logs, buckets, the sack, the jar, loose stones and the hanging lantern move; the bench, the hut, the mast, the
fire place and its pot, the bridge, fences, firewood, instruments and the big rocks take heat but do not move. Trees and bushes take no spell yet. Light things fly further than heavy ones. Behind the stones is the editable
ridge: approach its exposed side, press 4 and click to carve a block, press 5 to put
retained material back into an empty cell. Heat, push, excavate and fill all draw from
one mana pool. Costs and tools are temporary engineering placeholders.

## Input actions

Every key is an Input Map action with a stable name, defined in one place: the table in `scripts/controls.gd`
(`BINDINGS`). Keys are physical positions (WASD stays WASD on other layouts). To rebind, edit that row, or define an action
of the same name in `project.godot`: an action that already exists in the Input Map is left alone, so the project setting
wins. Players change the `lab` and `world` keys on the Controls page (Esc excepted); their choice wins over both. Mouse buttons are not actions.

| Action | Default key | Scope | What it does |
|---|---|---|---|
| `mao_move_forward` | W | lab | Move forward |
| `mao_move_back` | S | lab | Move back |
| `mao_move_left` | A | lab | Move left |
| `mao_move_right` | D | lab | Move right |
| `mao_run` | Shift | lab | Run (hold); faster flight |
| `mao_jump` | Space | lab | Jump; rise while flying |
| `mao_fly_down` | Ctrl | lab | Sink while flying |
| `mao_toggle_fly` | F | lab | Lab flight on or off (a lab tool, not a spell) |
| `mao_cultivate` | C | lab | Sit down and draw in mana; then hold it to breathe in, or just sit |
| `mao_recipe_heat` | 1 | lab | Select heat |
| `mao_recipe_push` | 2 | lab | Select push |
| `mao_recipe_both` | 3 | lab | Select heat then push |
| `mao_toggle_heat` | Q | world | Toggle heat in the recipe |
| `mao_toggle_push` | E | world | Toggle push in the recipe |
| `mao_gather` | G | lab | Take what lies or grows in front of you. In third person you step up to it if it is too far for your hand; any movement key ends the step |
| `mao_tool_wheel` | Z | lab | Hold: choose the tool in the hand with the mouse. Short press: the one before |
| `mao_quick_1` | 6 | lab | Throw or use what is in the first quick slot |
| `mao_quick_2` | 7 | lab | The same for the second |
| `mao_tool_cut` | 4 | world | Take the spade in the hand, to dig |
| `mao_tool_fill` | 5 | world | Take the spade in the hand, to put earth back |
| `mao_save` | F5 | lab | Save the world |
| `mao_load` | F9 | lab | Load the saved world |
| `mao_reset` | R | lab | Reset the world (the save is kept) |
| `mao_toggle_view` | Shift+V | lab | First or third person |
| `mao_swap_shoulder` | X | lab | Third person: look over the other shoulder |
| `mao_release_cursor` | Esc | lab | Close what is open, else the game menu |
| `mao_help` | F1 | lab | Show or hide the controls page |
| `mao_debug` | F3 | lab | Show or hide the debug overlay |
| `mao_time_of_day` | T | lab | Change the time of day (visual only) |
| `mao_reduce_flashes` | F4 | lab | Calmer spell effects (reduce flashes) on or off |
| `mao_workbench_open` | Tab | lab | Open the spell workbench |
| `mao_screen_character` | I | lab | Open the game screen at Character; again to close it |
| `mao_screen_bag` | B | lab | Open the game screen at the bag; again to close it |
| `mao_screen_spells` | K | lab | Open the game screen at Spells; again to close it |
| `mao_screen_previous` | Q | screen | Game screen: the section to the left (gamepad: left shoulder) |
| `mao_screen_next` | E | screen | Game screen: the section to the right (gamepad: right shoulder) |
| `mao_workbench_close` | Esc | workbench | Close the workbench |
| `mao_workbench_undo` | Ctrl+Z | workbench | Undo a structural edit |
| `mao_workbench_redo` | Ctrl+Y | workbench | Redo |
| `mao_workbench_redo_alt` | Ctrl+Shift+Z | workbench | Redo (second binding) |
| `mao_workbench_cast` | Ctrl+Enter | workbench | Cast the open graph |
| `mao_workbench_cast_pad` | Ctrl+Keypad Enter | workbench | Cast (keypad Enter) |
| `mao_fullscreen` | F11, Alt+Enter | shell | Full screen or window |

Ctrl and Shift are matched exactly: Ctrl+Z is undo and never Ctrl+Shift+Z. Esc is shared by two actions on purpose: the lab
reads it only while the workbench is closed. A test checks that this list names every action in the table.

## Things, bag and tools

Loose stones, slate, branches, yarrow, clay at the bank of the stream and splinters around the great crystal can be taken with G. A small glint
shows where something lies. Each keeps what it is made of, its weight and its warmth. The bag carries 30 kg in 40 places; what does not fit
stays where it is. Nothing grows back yet.

- **Bag (B).** Arrow keys or the mouse choose a thing; it turns on the right, with weight, warmth and, once you have looked at one
  closely (right mouse button) in the world, what it is made of. G puts it down in front of you (not where there is no room), 6 and 7 put it on a quick slot. Drag one place onto another to
  join or to change their order; "Split off" makes a second place.
- **Spade.** What you dig out is earth in the bag, and putting it back takes it out again. With a full bag it lies beside the hole as a heap.
  The spade reaches further than the hand, so you can dig about three times from one place before you have to step closer.
- **Lantern.** Lights the way in the hand, and goes on burning where you set it down. It needs no oil yet.
- **Mana splinter.** On a quick slot it gives its 15 mana once and is a grey splinter afterwards. There are three around the crystal.
- A thing in a save that this version does not know is kept and shown as unknown.

## Spell workbench (Tab)

Tab opens an overlay where you build a spell graph from the node kinds the core already has (heat, push, find, read,
compare, when, wait, remember, recall, const, channel, anchor), see whether it is valid, cast it on a target and read the
beat-by-beat trace. Each step is a card; cards are laid out left to right by what feeds what, with lines for the connections
(thick for order, thin for values). A step's id stays visible under its name, because the trace and the refusals use it. The mouse is released while it is open and the lab ignores 1/2/3, F5/F9 and R until you close it.

| Control | Action |
|---|---|
| Tab (closed) | Open the workbench |
| Esc | Close it |
| Tab / Shift+Tab (open) | Move focus between controls (Tab does not close it) |
| Enter / Space | Press the focused button; open a focused dropdown |
| Palette buttons (left) | Add a step of that kind; the tooltip shows its id |
| Dropdown beside a card input | Choose the step that feeds it; a wrong type is refused and the reason is shown |
| Arrows on an action card | Serve it earlier or later when mana is short |
| Ctrl+Z / Ctrl+Y (Ctrl+Shift+Z) | Undo / redo a structural edit |
| Ctrl+Enter | Cast |
| Example list + Open example | Load "Heat after a wait" or "Keep it warm" |
| Save / Load | The graph goes to its own file (`user://spell-workbench-v1.json`), not the world save |
| Step one beat | Advance the beat clock by one; "Auto beats" does it once a second |
| Trace / Safe view | What happened per beat; the safe view is what the core lets a viewer see |

**A reaction takes one beat.** A branch that is decided from a fresh reading (a `when` fed by a `read` and a `compare`) acts on
the next beat, not in the beat of the reading, and the new reading it would need is taken then, not earlier. So the
"Keep it warm" example shows nothing on its first beat and each heat lands a beat after the tick that asked for it. The
direct 1 / 2 / 3 recipes have no reading and still act at once. The clock only moves one beat at a time.

Every refusal carries a stable code (for example `MissingInput` and its place `h.target`); the sentence you read comes from
one text table (`scripts/workbench_text.gd`), and a code the table does not know is shown as "Refused (code X)". A refused cast
(invalid graph, too many instances) debits no mana. Casting needs the target within reach of the camera; the lab
uses a proxy for contact. The old 1/2/3 recipes work exactly as before and do not use the workbench.

## Local event log (off by default)

The lab can write a small log of what happened in your session, **only on your machine and only if you turn it on**.
**Nothing is sent anywhere: the lab has no telemetry and no network code.** To enable it, start the game with the environment
variable `MAO_LAB_LOG=1`, or with the command-line argument `-- --mao-log`. Without that, nothing is written.

When on, it appends one JSON line per event to `mao-lab-events.jsonl` in the game's user data folder (next to the saves,
`%APPDATA%\Godot\app_userdata\MAO _ World Lab\`). It records: a sequence number, the event name (cast, a refused row, save,
load, terrain tool, graph save, graph load), `ok` or `refused`, the stable refusal code, the beat number and small counts. It
does **not** record file paths, your user or machine name, anything you typed, graph contents or the time. The file is capped
at 256 KiB; when it would pass that, it becomes `mao-lab-events.jsonl.1` (one older file is kept, replacing the previous one) and
a new file starts. Delete both files at any time. The format (`mao.lablog/1`) is a lab experiment with no stability promise.

## What to expect

Stones you can heat and shove, a ridge you can dig into, one shared mana bar, one save
slot (F5/F9) stored under `%APPDATA%\Godot\app_userdata\` in a folder named after the project ("MAO _ World Lab").
Loading returns you to the safe platform.

**What F5 / F9 keep.** Mana, the cast counter, stone temperatures and positions, the recipe, terrain edits, the bag,
the tool in the hand and everything put down or thrown, and now a **spell that is still running**: its pending ticks and requested reactions (for example the next beat of a repeating wait, or the heat a reading asked for),
what it remembered, and the beat counter. After F9 the workbench says in one line that the spell resumes at that beat and
carries on from the next beat: nothing already cast is cast again, nothing is debited twice, and time that passed
while saved is not played back. The workbench's trace text and your open graph are not part of the world save (the graph
has its own Save / Load); the trace restarts. A save made by an older build still loads (no running spell). A save
this build cannot fully read (corrupt, or made by a newer build) is refused whole: nothing changes, including a running
spell and the terrain, and the overlay tells you why. If a saved spell uses a node version this build cannot run, the
world loads and that spell stays asleep (dormant) and is kept, not erased, when you save again.

## Not verified

**The interface has only been looked at in screenshots** from a software renderer (`tools/screenshot`), at 1280x720, 1920x1080
and 2560x1440. Mouse feel, motion, the cursor release/capture and real GPUs are unchecked. You connect steps with dropdowns;
the lines only show the result, and cards cannot be dragged (the model stores positions, the view works out its own).
The sound has been measured (loudness, clicks, timing), but nobody has listened to it yet.
What is tested headless: the model, the control tree driven by the signals the controls emit (button pressed, option
selected, key events), the lab wiring, and the saves.

This build was produced on Linux in CI and **has never been run on Windows by the agent
that made it**; no display or GPU was available. The Linux headless test suite (24/24
integrated tests) passed for the code, but the Windows export, rendering, input feel,
mouse capture and performance are untested. Expect rough edges.

## Known limits

The workbench is a lab tool: one running spell at a time (a world save with several is loaded, and the first one drives the overlay), graphs in their own file. No production spell graph, no infinite terrain, no multiplayer, no music. Terrain is the
temporary Godot/GDScript layer. Unsigned exe; the zip is about 100 MB because it bundles
the Godot engine and the .NET runtime.

## Report a problem

Open an issue in the repository. Include the zip name (it contains the commit),
your Windows version and GPU, what you pressed, and the log file from
`%APPDATA%\Godot\app_userdata\MAO _ World Lab\logs\godot.log`. Do not attach personal files.
