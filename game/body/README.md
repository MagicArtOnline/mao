# The player's character

| File | Job |
|---|---|
| `avatar.gd` | the character in the world: follows the player's collision shape, never moves it. What other parts use: `sit`, `seated`, `breath`, `hand`, `chest`, `act`, `look_closely` |
| `body.gd` | the interface to a body: `skeleton`, `wear(record)`, `set_seen`, `set_shadow_only`, `give`, `triangles`, the signal `reshaped` |
| `preset_body.gd` | the body used now: one finished character from `presets/` |
| `motion/Motion.cs` | chooses and mixes poses each physics step |
| `motion/Poses.cs` | every held or played pose, as numbers to edit |
| `motion/Gait.cs` | legs on the ground: feet that stand stay where they stand, steps, slopes |
| `motion/Figure.cs`, `Rig.cs`, `Turns.cs` | a pose as wishes for hips, hands and feet; those wishes as bones, for any height and build; arithmetic |

There are no recorded animations and no downloaded ones. Poses are measured in arm and leg lengths, so a tall and a short body share them.
Nothing here is a rule of the game: reach, targets and the collision shape do not depend on the body that is worn.

## The body, and what happens when the character lab is merged

The character maker lives in `labs/character` and is still changing, and `game/` may not depend on `labs/`. So the game holds one finished
character, `presets/traveller.scn` (skeleton of 53 named bones and two eyes, one skinned mesh, five materials, about 61,000 triangles), written by
[tools/body-preset](../../tools/body-preset/README.md). Its shape comes from the lab's body data, which is CC0 (MakeHuman / MPFB; the lab's
README names the source and its version).

When the lab is merged:

1. Move its `model/`, `view/CharacterView.cs`, `GodotMesh.cs`, `Materials.cs`, `shaders/` and `data/` into `game/body/`, with its checks.
2. Write `made_body.gd` (extends `body.gd`) around `CharacterView`: `wear` reads a record and emits `reshaped`. `avatar.gd` names it instead of `preset_body.gd`.
3. Set on the skeleton what `Rig.cs` reads: the metas `lift`, `arms_out` and `feet_apart` (see `Bake.cs`; without them it uses usual values).
4. Give the lab's shaders the three things `Bake.cs` adds: `seen` (fade by dots), `sky_known` with the sky light, and no effect on shadows.
5. Building a mesh takes a noticeable time; do it off the main thread, or behind the character maker's page.
6. Decide where the record is saved. It is not in a save now.
7. Delete `preset_body.gd`, `presets/` and `tools/body-preset/`.
