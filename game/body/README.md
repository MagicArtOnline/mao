# The player's character

| File | Job |
|---|---|
| `avatar.gd` | the character in the world: follows the player's collision shape, never moves it. What other parts use: `sit`, `seated`, `breath`, `hand`, `chest`, `act`, `look_closely` |
| `body.gd` | the interface to a body: `skeleton`, `wear(record)`, `set_seen`, `set_shadow_only`, `give`, `triangles`, the signal `reshaped` |
| `made_body.gd` | the body used now: any character of the creator, from its share code |
| `person.gd` | who a new player is, and the character made last (`user://mao-character.cfg`) |
| `figure/CharacterView.cs` | the character as a node: skeleton, mesh, materials, face |
| `figure/Workshop.cs` | makes the meshes of a record on other threads |
| `figure/GodotMesh.cs`, `Materials.cs`, `Surfaces.cs`, `LivingFace.cs` | the arrays, what they are drawn with, the pictures, and eyes, mouth and moods |
| `shaders/`, `data/` | skin, eyes, hair and cloth; what `core/MAO.Character` and the materials read |
| `shots/` | takes the pictures of characters used in reviews; not in an exported game |
| `motion/Motion.cs` | chooses and mixes poses each physics step |
| `motion/Poses.cs` | every held or played pose, as numbers to edit |
| `motion/Gait.cs` | legs on the ground: feet that stand stay where they stand, steps, slopes |
| `motion/Figure.cs`, `Rig.cs`, `Turns.cs` | a pose as wishes for hips, hands and feet; those wishes as bones, for any height and build; arithmetic |

There are no recorded animations and no downloaded ones. Poses are measured in arm and leg lengths, so a tall and a short body share them.
Nothing here is a rule of the game: reach, targets and the collision shape do not depend on the body that is worn.

## The body

What a person looks like is decided without an engine, in [core/MAO.Character](../../core/MAO.Character/README.md): a record of numbers
goes in, meshes come out. That page also names the sources and licences of the body, head and hair data. The screen where a player makes a
character is in `../creator/`.

- **Making one takes seconds, wearing it milliseconds.** `CharacterView.Prepare(code)` starts the work on other threads; the loading
  screen waits for it (`shell/world_loader.gd`), and a change during play appears when it is ready (`wear_soon`).
- **What the game asks of the materials** is in `shaders/in_world.gdshaderinc`: `seen` (fading by dots near the camera), `sky_known` with
  the sky light, and no effect on shadows. All materials of a character include it.
- **What the poses ask of a body** is on the skeleton as metas: `lift`, `arms_out`, `feet_apart` (written by `Workshop`, read by `Rig.cs`).
- **Saving**: a world save holds the share code under `person`. The code names its own version (`MAOC2.`). A save without one opens with
  the default character; a code that cannot be read refuses the save and changes nothing.
- The files in `data/` are read as they are, not imported: pictures have a committed `.import` with `importer="keep"`, the others are in the
  include filter of `export_presets.cfg`. A new kind of file needs one of the two, or an exported game lacks it.
