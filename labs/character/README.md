# MAO: character lab

An experiment: how far can one body, one skeleton and one plain record go in letting players look the way they choose,
including their own starter clothes? Every range, colour and number here is a prototype value, not a design decision.
Nothing in `core/` or `game/` depends on this folder.

## Run

```sh
dotnet build labs/character/MAO.CharacterLab.csproj     # Godot 4.8 .NET, .NET SDK 10
godot-mono --path labs/character                        # the creator screen
dotnet run -c Release --project labs/character/checks/CharacterModel.Checks.csproj -- --report   # no Godot needed
godot-mono --path labs/character res://shots.tscn -- out=DIR who=0,3,random:7 view=full,face-side light=dusk pose=walk:0.25
```

`-- pages=DIR` on the creator saves a picture of its pages and quits.

## What is here

| Folder | What |
|---|---|
| `model/` | engine-free C#: the record, its checks and text form, body shaping, clothes, hair, marks, poses |
| `view/`, `shaders/` | the Godot side: meshes, materials, creator screen, picture taker |
| `ui/` | a frozen copy of four files of `game/ui`, so that the screen looks like the game |
| `data/body.bin` | the baked body |
| `tools/bake_body.py` | makes `body.bin` from the source data |
| `checks/` | console checks, also run by `tools/run_all.py` |

One body (one topology, 53 bones and two eyes) is formed by 411 sparse blend shapes. The player gets 56 controls for the
body and 96 for the face, 34 of which can differ from left to right: height 145 to 210 cm, a continuous feminine to
masculine axis, adult age, muscle, weight and length of each part of the limbs, and position, size and shape of every part
of the face. Nothing is locked to a body type. Combinations that would look wrong are eased, and the creator says so. Skin,
eyes, hair (seven styles, among them two coily ones and locs, or none), up to eight tattoos or scars from built-in
ornaments or an own drawing, and shirt or tunic, trousers, coat and boots are all made from parameters.

**Adults only, and no undressed state.** The bake reads adult shapes only. Skin under the underwear does not exist in
`body.bin`: the underwear is the surface there. The bake stops if such a point survives, and a check repeats it.

## Where the body comes from, and its licence

| | |
|---|---|
| Source | [makehumancommunity/mpfb2](https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc) at `30c159e4632ce72a6c0c6ec9650987cf432608cc`: base mesh, shape targets, rig, weights, masks (461 files) |
| Data licence | CC0 1.0: [LICENSE.md, part C](https://github.com/makehumancommunity/mpfb2/blob/30c159e4632ce72a6c0c6ec9650987cf432608cc/LICENSE.md); the mesh and target files also say so in their own headers |
| Code licence | GPLv3 there, AGPLv3 in [makehuman](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md). **No code of either was used or copied**: `bake_body.py` was written here and only reads data |
| Output | part D of both files: no claim on what is made with the tools |
| In git | `data/body.bin`, 2905236 bytes, SHA-256 `11f1ae9c71c6a437bc460ddca569104f30d6314163451480a2138faef06661a4` |
| Not in git | the source checkout, the bake's Python packages, all pictures |

Community packs for those tools carry other licences; none is used. Hair, clothes, eyes' surface detail, ornaments and
all shaders are made here in code. No real person and no existing character was a model.

## Controls are data

- `model/Schema.cs`: one row for each control, with a number that never changes, a page, a start value and the words at both
  ends. The creator, the record, the random people and the checks read these rows. The pages, the camera place of each and the
  marks for shaping by hand are rows too.
- `model/Pulls.cs`: which source shapes a control moves and how far; what is eased when many controls of a page pull at once.

To add a control: a row in each, and if the shape is not baked yet, a name in `tools/bake_body.py` and a new bake.

## The creator

Tabs for start, body, face, look and clothes; a page for each part, with the simple controls first and the rest under "More
detail"; a search over all of them. The camera goes to the open part. Each control and each page can be reset, a page can be
varied alone or locked against random changes, and paired controls can be split into left and right. Marks on the body and
face can be dragged with the mouse; Shift changes one side only.

## The record

`MAOC2.` and URL-safe text that holds only what differs from the average person: at most about 260 characters for the random
people in the checks, 557 with everything changed, eight marks and a full drawing. JSON is the readable form. `MAOC1.` codes still open:
`model/RecordV1.cs` turns them into the new entries. An entry a build does not know is refused, not dropped.
It holds only the look, no name or account. It has a version and a check value; an unknown version, unknown entry, value
out of range or damaged text is refused with a reason, never repaired silently. A code is shown first and applied
only when the player agrees. Looks must never change strength or reach.

## Limits stated and checked

- At most 80,000 triangles and 5 draws (skin, eyes, lashes, cloth, hair) for one character close up. **That is a close-up
  budget.** There are no simpler versions for distance yet; many characters at once need them.
- Clothes cover the body: characters are drawn from eight sides without an engine, and pixels of skin, of a covered layer or
  of nothing are counted, at slider extremes in six outfits, standing and walking, and with every body
  control alone at both ends. The allowed remainders are a few pixels
  of 8 mm, chosen after measuring (`Limits` in `checks/Program.cs`). This finds faults; it does not prove a perfect
  fit. Not looked at: the lowest 12 cm of a long hem, what shows through the open front of a coat, and slider
  combinations outside the tested ones.
- Standing hands are outside skirts and coats, outlines widen downwards without a step, muscle and weight each do the same
  whatever the other is set to, and the ends of both are clearly apart (all measured in `checks/`).
- Building one person takes about 0.12 s of one processor core on the development machine (shape alone 0.01 s), in the
  background. That is no statement about the game.
- **Speed was not measured.** All pictures so far came from software rendering. The target (RTX 3050, 1080p, 60 pictures a
  second, many characters) is open.

## Clothes

A garment is cut from the body's own cloth surface, so it has the same skeleton and the same shapes, and each kind has a
written mask of the skin it hides. This sits behind `IGarmentFitter` so that it can be replaced. **The method has not been
checked against patents**; that check is open before any use in a product.

## How the game would use it

`model/` has no engine in it and could move into a `core/` project. The game would store the record with the player, send the
code to others, build the meshes in the background as `view/CharacterView.cs` does, and keep them until the look changes. A
server would run the same validation. In first person the head is not drawn and the hands and sleeves are the same body.

## What needs an artist or more work

- **Hair**: strips and shells read as thick locks close up, hairlines are a bit hard, beard edges a bit square.
- **Clothes**: shoulders look a little square, folds are a pattern, not the result of a cut.
- **Shapes**: some controls are quiet (ribcage width, back muscle, upper arm weight, back of the neck) and a few look alike
  (square jaw and wide chin). The edge of the underwear at the neckline is slightly jagged close up.
- **Hands and feet** have few controls, because the source has few shapes for them; there are none for nails.
- **Faces**: believable but related to each other, because all come from one source. There are no
  expressions, no blinking and no speech.
- **Motion**: idle and walk are simple formulas to judge shapes in motion, not animation. Cloth does not simulate.
- Distance versions, hats, jewellery and gloves do not exist.
