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
| `data/face.bin` | the baked head: faces, expressions, mouth inside, lids; its licence is `data/FACE-LICENSE.txt` |
| `data/clothes.bin`, `data/textures/cloth_*.webp` | the baked clothes and one picture of folds and stitches for each |
| `data/hair.bin`, `data/textures/` | hair as strips on the average head, and three small pictures: strands, skin, face |
| `tools/bake_body.py` | makes `body.bin` from the source data |
| `tools/bake_face.py`, `tools/face/` | make `face.bin` from `body.bin` and the source of the head |
| `tools/blender/` | makes the hair and the pictures in Blender, by script |
| `tools/dressing/` | drafts, sews, hangs and bakes the clothes (see Clothes) |
| `checks/` | console checks, also run by `tools/run_all.py` |

One body (one topology, 53 bones and two eyes) is formed by 411 sparse blend shapes. The player gets 56 controls for the
body and 108 for the face, 34 of which can differ from left to right: height 145 to 210 cm, a continuous feminine to
masculine axis, adult age, muscle, weight and length of each part of the limbs, and position, size and shape of every part
of the face. Nothing is locked to a body type. Combinations that would look wrong are eased, and the creator says so. Skin,
eyes, hair (21 styles or none), eight beards, stubble, six brow shapes, up to eight tattoos or scars from built-in
ornaments or an own drawing, and a starter wardrobe (see Clothes) are all made from parameters.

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

## The head, its faces and expressions

| | |
|---|---|
| Source | [USC-ICT/ICT-FaceKit](https://github.com/USC-ICT/ICT-FaceKit/tree/da5f95a607f5e6b37755b38d3385d7f2853732e5) at `da5f95a607f5e6b37755b38d3385d7f2853732e5`, the "Light" face model: the neutral head, 60 of its 100 identity shapes, 55 expression shapes |
| Licence | MIT, Copyright (c) 2020 USC Institute for Creative Technologies: [LICENSE](https://github.com/USC-ICT/ICT-FaceKit/blob/da5f95a607f5e6b37755b38d3385d7f2853732e5/LICENSE), SHA-256 `b20a78d8fc51657e14f3e00c8abb538d786ad00aa63210328c22565e583167e1`. **Its text must go with every copy**: `data/FACE-LICENSE.txt` |
| In git | `data/face.bin`, 3287125 bytes, SHA-256 `de59458b3e77c18b50f46b620a22dc97af75b6eba27b8266464319fdf38424be`, format `mao.lab.face/1` |
| Not in git | the source checkout, the bake's Python packages |

```sh
uv run --with numpy,scipy,trimesh,embreex,rtree tools/bake_face.py --ict PATH-TO-ICT-FaceKit     # about a minute
```

- **One head, two layers.** The visible skin of head and upper neck is new. The old head of `body.bin` stays as a hidden
  carrier: each new point is tied to a few old ones, so every older slider, drag mark, weight and age works on it unchanged.
  The new skin starts on a plane round the neck and is sewn to the old ring there. In a shaped body the points of the old
  body come first, the new head's from `BodyData.FaceFirst` on.
- **Faces** (`Faces.cs`): 32 starting faces, each a random draw from the 60 identity shapes. They are nobody: no scan of a
  person is in them. A record takes two, mixes them, and may take the shape of the head, eyes, nose, mouth or ears from
  another. The body type also makes a face softer or stronger, the years move flesh and skin and not only add lines
  (tables in `FaceShaper.cs`), and "uneven" adds a natural difference between the two sides.
- **Expressions** (`Expressions.cs`, `FaceLife.cs`, `Speech.cs`): nine moods, a look direction with lids that follow, blinks
  and small jumps of the eyes, and mouth shapes guessed from the letters of a text. They are momentary and not in the record;
  only the resting mouth, brows and lids are. Up to 32 muscle groups work at once in the vertex shader
  (`shaders/face.gdshaderinc`) from two pictures shared by all people. Brows, beard, lashes and the wet edge of the lid ride on the same
  moves; lids slide over the eyeball and its clear front.
- **Triangles**: head with mouth and eyes 21,479. If a whole character would pass 80,000, a lighter head (7,399) is drawn. Two
  farther versions of the head are in the mesh for distance; clothes have none yet.

In pictures: `res://shots.tscn -- who=0 view=portrait,eye,mouth light=studio face=Happy,blink:0.5,look:20:-10,say:hello`.

## Hair, beards, brows, lashes, skin and eyes

All of it is our own work, made by scripts in `tools/blender/` with Blender 5.3 (its licence does not cover what is made
with it). No hair or skin pack, scan, photo or add-on was used; the only outside data is the CC0 head above.

```sh
cd labs/character
blender -b --factory-startup -P tools/blender/hair_atlas.py            # data/textures/hair.png
blender -b --factory-startup -P tools/blender/hair.py                  # data/hair.bin, all styles, a few minutes
blender -b --factory-startup -P tools/blender/hair.py -- locs "bun"    # only these, the rest stays
blender -b --factory-startup -P tools/blender/skin.py                  # data/textures/skin.png and face.png
```

| File | Bytes | SHA-256 |
|---|---|---|
| `data/hair.bin` | 1491342 | `91f70e35fb70969e65391654b6741eb31bfc4367f833b084f2d2920c511b23a8` |
| `data/textures/hair.png` | 808602 | `902678b5528a8954dfe6ca067c07225b5d4fd7d0610847266334aad0859a3b13` |
| `data/textures/skin.png` | 601318 | `c1df395bbef52da429a772f164f8b8ff51427949e0b26be163090f4ade8db406` |
| `data/textures/face.png` | 162262 | `8b0e1acc6b8263b96494e82cc69eb652610c5c2487a97d9336a5d2284205dfc8` |

- **Hair**: `styles.py` grows guide lines from the scalp of the average head and turns them into strips with a baked strand
  picture. Fine hairs along the hairline soften the edge. `HairFit` lays the strips on the shaped head, keeps them out of
  skin and lets long hair lie on clothes; `Hairdresser` makes the surface. Length, volume, colour, root colour and grey are
  sliders. To change a style, edit its function in `styles.py` and run `hair.py` with its name.
- **Beards and brows** (`face_hair.py`) are made the same way. Stubble is painted by the skin shader. On coily hair the
  beard is coily too. **Lashes** (`model/Lashes.cs`) grow along the edge of the lids, whatever shape the eyes have.
- Hair and beard together have a limit (`Hairdresser.MostTriangles`); a very full pair loses some finer strips evenly.
- One draw holds all four. `Hairdresser.Simpler` 1 leaves out the finest strips, 2 keeps only the closed layer, for distance.
  Nothing chooses it by distance yet.
- **Skin**: pores and fine lines computed at a high resolution and baked down to a repeating picture, a second picture for the
  folds, blood and shine of a face, soft red light at the edge of shadows, and muscles as slopes that follow the sliders.
- **Eyes**: an iris that lies behind a clear front, the shadow of the lids, and the line of tears.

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

- At most 80,000 triangles and 4 draws (skin, eyes, cloth, hair with beard, brows and lashes) for one character close up. **That is a close-up
  budget.** Hair has a simpler version for distance, body and clothes do not; many characters at once need them.
- Clothes cover the body: characters are drawn from eight sides without an engine, and pixels of skin, of a covered layer or
  of nothing are counted, at slider extremes in six outfits, standing and walking, and with every body
  control alone at both ends. The allowed remainders are a few pixels
  of 8 mm, chosen after measuring (`Limits` in `checks/Program.cs`). This finds faults; it does not prove a perfect
  fit. Not looked at: the lowest 12 cm of a long hem, what shows through the open front of a coat, and slider
  combinations outside the tested ones.
- Every hair, beard and brow style is laid on extreme heads and faces, and points deep in the skin or before an eye are counted
  (`checks/HairChecks.cs`). Not looked at: strips that cross each other, and hair in motion against cloth.
- Standing hands are outside skirts and coats, outlines widen downwards without a step, muscle and weight each do the same
  whatever the other is set to, and the ends of both are clearly apart (all measured in `checks/`).
- Building one person took 0.23 s in the median, 1.0 s at worst (shape alone 0.01 s), on the development machine while it
  was busy with other work. It happens in the background. That is no statement about the game.
- **Speed was not measured.** All pictures so far came from software rendering. The target (RTX 3050, 1080p, 60 pictures a
  second, many characters) is open.

## Clothes

Every garment is drafted as flat pattern pieces, sewn and hung on dress forms by Blender's cloth simulation, and baked. Folds
come from weight, cut and waistbands. Nothing is simulated in the game. All of it is our own work, made by the scripts in
`tools/dressing/`; no pattern, scan or model of anyone else was used.

| Garment | Kinds |
|---|---|
| Top | linen shirt; tunic or long robe (the same slider, from the length on); belted robe; knitted jumper with ribs |
| Legs | trousers with waistband, fly and pockets; long skirt |
| Over it | coat with collar and buttons, open as far as wanted; cloak with a hood lying on the back and a clasp |
| Feet | laced boots, ankle to knee; low shoes |
| Belt | leather with buckle and strap end, with or without a pouch |

Length, sleeves, fit, collar, cloth (linen, wool, leather, canvas, knitting), colours, patterns, wear and own drawings work on all of
them. The pattern lies on the flat pieces, so stripes keep their width and follow the grain, as in sewn clothes.

**How a garment gets on a body, exactly** (for the review below):

1. *Forms.* Six bodies of this lab (`model/DressForms.cs`: feminine, masculine, thin, both full, strong) are written out by
   `checks -- --forms`. Each garment is drafted from the measures of each form (`drafts.py`), with the same triangles on all six
   (`pattern.py`), sewn (`sew.py`) and hung on the form, which stands still (`drape.py`). Boots and shoes are modelled round each foot
   instead (`boots.py`).
2. *Bake* (`bake.py`). Each point of the garment stores eight points of the body's own surface with fixed shares, chosen once, by
   distance, on the first form. For every form it stores one vector: where the point hung, less the shared average of those eight points, turned back
   from the stance into the rest pose. The fine surface and the drawn details (`relief.py`: stitches, plackets, pockets, ribs, eyelets) become one
   picture of slope and shadow per garment.
3. *In the game* (`model/Dresser.cs`). The person's body is measured at 13 places; each form gets a share by how near its measures
   are. A point of the garment is the average of its eight body points, as this person has them, plus the six stored vectors mixed by those shares. The fit
   slider scales only the part of the vector that stands off the body.
4. *Two corrections.* A point that lies inside the body, or inside a garment already worn, is lifted along the body's normal, its neighbours a
   little less. How far the clothes worn so far stand off is remembered as one number per point of the body.
5. *Cut* (`SewnCloth.Cut`): hem and sleeve length cut the triangles; edges are then turned in to a rounded, thick border.
6. *Hidden parts* (`model/Cover.cs`): skin and inner clothes that lie further than 3 to 4.5 cm inside the edge of what covers them are not drawn.
7. *Motion*: the garment has its own bone weights, taken from the same body points, and moves by the ordinary skeleton.

There is no cage, no inner or outer helper surface stored with a garment, no deformation of one garment by a cage of another, and no layering order
beyond the fixed order of dressing. **The method has not been checked by a lawyer against patents on layered clothing; that check is open before
any use in a product.** It sits behind `IGarmentFitter`, so it can be replaced.

**To add a garment**: write its pieces and seams in `drafts.py` (30 to 60 lines; `upper`, `sleeves`, `ring_band` do most of a top), give its cloth in the table
in `drape.py`, its drawn details in `relief.py`, add the name at the end of `ORDER` in `bake.py` and to `Wardrobe.Choice`, and a choice in `Schema`. Then:

```bash
export MAO_DRESSING=/some/work/folder        # not in git
dotnet run -c Release --project checks/CharacterModel.Checks.csproj -- --forms $MAO_DRESSING/forms
blender -b --factory-startup -t 3 -P tools/dressing/drape.py -- shirt   # one to two minutes a form
blender -b --factory-startup -t 3 -P tools/dressing/boots.py
blender -b --factory-startup -t 3 -P tools/dressing/bake.py             # reads all that is there, writes data/
```

## How the game would use it

`model/` has no engine in it and could move into a `core/` project. The game would store the record with the player, send the
code to others, build the meshes in the background as `view/CharacterView.cs` does, and keep them until the look changes. A
server would run the same validation. In first person the head is not drawn and the hands and sleeves are the same body.

## What needs an artist or more work

- **Hair**: short hair and beards are made of small cards that can be seen as cards very close up; hair does not move by itself.
  At full length loose hair stands out stiffly over the shoulders. Volume does little to straight and braided styles, and
  length nothing to a bun.
- **Clothes**: folds are those of a person standing still; they turn with the bones and do not form anew when an arm lifts. Sleeves bunch
  hard in the armpit. One hood, lying down; it cannot be worn up. A tailor's eye for the cut is still missing.
- **Shapes**: some controls are quiet (ribcage width, back muscle, upper arm weight, back of the neck) and a few look alike
  (square jaw and wide chin). The edge of the underwear at the neckline is slightly jagged close up.
- **Hands and feet** have few controls, because the source has few shapes for them; there are none for nails.
- **Faces**: made from statistics, so real single features (a scar, a broken nose, a strong fold) need a hand. Speech is guessed
  from letters, not from sound. Teeth and tongue are the same for all people. Skin wrinkles do not deepen with an expression.
- **Motion**: idle and walk are simple formulas to judge shapes in motion, not animation. Cloth does not simulate.
- Distance versions of clothes, hats, jewellery and gloves do not exist.
