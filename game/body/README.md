# The player's character

| File | Job |
|---|---|
| `avatar.gd` | the character in the world: follows the player's collision shape, never moves it. What other parts use: `sit`, `seated`, `breath`, `hand`, `chest`, `act`, `look_closely`, `give` (a lantern or a tool in the hand), `shove`, the signal `footstep(left, at, ground, strength)` |
| `reactions.gd` | when the face shows something: a set look for a cast, a wince for a refused one |
| `body.gd` | the interface to a body: `skeleton`, `wear(record)`, `set_seen`, `set_shadow_only`, `give`, `triangles`, the signal `reshaped` |
| `traveller/traveller_body.gd` | the one body there is: the traveller. Puts his materials on, picks the level of detail |
| `traveller/face.gd` | blinking, irises that follow the eye bones, moods and sounds of speech |
| `traveller/shaders/` | how light falls on him: `drawn_light.gdshaderinc` for all, one shader each for skin, eyes, hair and cloth |
| `motion/Motion.cs` | chooses and mixes poses each physics step |
| `motion/Poses.cs` | every held pose, as numbers to edit |
| `motion/Acts.cs`, `Deeds.cs` | what trunk and hands do for spells, tools and things, over any pose of the legs; and when |
| `motion/Airborne.cs`, `Resting.cs` | a jump or fall up to the landing; the rare small moments of standing |
| `motion/Carried.cs` | weight: hips, trunk and arms come after the player's shape, which changes speed at once |
| `motion/Trail.cs` | spring movement for bones whose name begins with hair, scarf, coat, cape, tail, strap or cloth: the coat, the mantle and the tied hair in the game |
| `motion/Gait.cs` | legs on the ground: feet that stand stay where they stand, stairs, slopes |
| `motion/Figure.cs`, `Rig.cs`, `Turns.cs` | a pose as wishes for hips, hands and feet; those wishes as bones, for any height and build; arithmetic |

There are no recorded animations and no downloaded ones. Poses are measured in arm and leg lengths, so a tall and a short body share them.
Nothing here is a rule of the game: reach, targets and the collision shape do not depend on the body that is worn.

## The traveller

An adult man, 1.8 m, made by the scripts in [art/traveller](../../art/traveller/SOURCES.md), which write `traveller/traveller.glb`:

    uv run --with numpy --with scipy --with embreex --with fast-simplification --with pillow art/traveller/build.py DIR

DIR is a checkout of the source named there. `tokens.py` holds every colour, `outfit.py` the clothes, `hair.py` the locks, `head.py` the
shape of the face, `express.py` its looks. Pictures: `SHOT_DRIVER=traveller tools/screenshot/run.sh`.

- Three levels of detail (up to 45,000, 15,000 and 5,000 triangles, four materials), switched by how large he is in the picture.
- 53 named bones and two eyes that the movement poses, and 31 that hang and swing (`motion/Trail.cs`); the mantle rests on the left arm through the eight named `cape_arm_...`.
- Light: two soft steps with coloured shade, for sun, fire and lantern alike. His own nose throws no shade on his face; in Forward+ his
  fringe throws none either, because shadows are looked up a little in front of the skin, which Compatibility cannot do.
- Paint is in the colours of the points (the fourth number is painted shade); the second texture place says cloth, leather or metal and how
  strongly the sewn lines show. The one texture, `cloth_folds.png`, holds folds and seams of the clothes: how the surface
  leans (red, green), painted shade (blue) and how light the cloth is (alpha), found by the third texture place. The build makes it too.

## Another body

Extend `body.gd` and name it in `avatar.gd`. The skeleton needs the bones and the rest without rotation; the metas `lift`, `arms_out` and
`feet_apart` tell `Rig.cs` how it stands.
