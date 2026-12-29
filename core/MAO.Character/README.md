# MAO: people

An experiment: how far can one body, one skeleton and one plain record go in letting players look the way they choose,
including their own starter clothes? Every range, colour and number here is a prototype value, not a design decision.

## Run

```sh
dotnet run -c Release --project core/MAO.Character.Checks/MAO.Character.Checks.csproj -- --report   # no Godot needed
dotnet build game/MAO.WorldLab.csproj
godot-mono --path game res://body/shots/shots.tscn -- out=DIR who=0,3,random:7 view=full,face-side light=dusk pose=walk:0.25
```

## Where it is

| Folder | What |
|---|---|
| here | engine-free C#: the record, its checks and text form, body shaping, clothes, hair, marks, poses, the life of a face |
| [`core/MAO.Character.Checks`](../MAO.Character.Checks) | console checks, also run by `tools/run_all.py` |
| `game/body/figure/`, `game/body/shaders/` | the Godot side: meshes and materials |
| `game/creator/` | the screen that makes a character |
| `game/body/shots/` | the picture taker, for review; not in the exported game |
| `game/body/data/body.bin` | the baked body |
| `game/body/data/face.bin` | the baked head: faces, expressions, mouth inside, lids; its licence is `game/body/data/FACE-LICENSE.txt` |
| `game/body/data/clothes.bin`, `game/body/data/textures/cloth_*.webp` | the baked clothes and one picture of folds and stitches for each |
| `game/body/data/hair.bin`, `game/body/data/textures/` | hair as strips on the average head, and small pictures: strands of hair, skin, head, hand, eye |
| `tools/character/bake_body.py` | makes `body.bin` from the source data |
| `tools/character/bake_face.py`, `tools/character/face/` | make `face.bin` from `body.bin` and the source of the head |
| `tools/character/blender/` | makes the hair and its picture in Blender, by script |
| `tools/character/dressing/` | drafts, sews, hangs and bakes the clothes (see Clothes) |
| `tools/character/bake_skin.py`, `tools/character/skin/` | paint skin and eyes |

`game/body/data/textures/*.import` hold one line, "keep": Godot then leaves the pictures as they are and exports them, which the code
needs, as it reads the files itself. A new picture needs such a file too (a test looks).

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
| In git | `game/body/data/body.bin`, 2905236 bytes, SHA-256 `11f1ae9c71c6a437bc460ddca569104f30d6314163451480a2138faef06661a4` |
| Not in git | the source checkout, the bake's Python packages, all pictures |

Community packs for those tools carry other licences; none is used. Hair, clothes, eyes' surface detail, ornaments and
all shaders are made here in code. No real person and no existing character was a model.

## The head, its faces and expressions

| | |
|---|---|
| Source | [USC-ICT/ICT-FaceKit](https://github.com/USC-ICT/ICT-FaceKit/tree/da5f95a607f5e6b37755b38d3385d7f2853732e5) at `da5f95a607f5e6b37755b38d3385d7f2853732e5`, the "Light" face model: the neutral head, 60 of its 100 identity shapes, 55 expression shapes |
| Licence | MIT, Copyright (c) 2020 USC Institute for Creative Technologies: [LICENSE](https://github.com/USC-ICT/ICT-FaceKit/blob/da5f95a607f5e6b37755b38d3385d7f2853732e5/LICENSE), SHA-256 `b20a78d8fc51657e14f3e00c8abb538d786ad00aa63210328c22565e583167e1`. **Its text must go with every copy**: `game/body/data/FACE-LICENSE.txt` |
| In git | `game/body/data/face.bin`, 3287125 bytes, SHA-256 `de59458b3e77c18b50f46b620a22dc97af75b6eba27b8266464319fdf38424be`, format `mao.lab.face/1` |
| Not in git | the source checkout, the bake's Python packages |

```sh
uv run --with numpy,scipy,trimesh,embreex,rtree tools/character/bake_face.py --ict PATH-TO-ICT-FaceKit     # about a minute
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
  (`game/body/shaders/face.gdshaderinc`) from two pictures shared by all people. Brows, beard, lashes and the wet edge of the lid ride on the same
  moves; lids slide over the eyeball and its clear front.
- **Triangles**: head with mouth and eyes 21,479. If a whole character would pass 80,000, a lighter head (7,399) is drawn. Two
  farther versions of the head are in the mesh for distance; clothes have none yet.

In pictures: `res://body/shots/shots.tscn -- who=0 view=portrait,eye,mouth light=studio face=Happy,blink:0.5,look:20:-10,say:hello`.

## Hair, beards, brows, lashes, skin and eyes

All of it is our own work, made by scripts: hair in `tools/character/blender/` with Blender 5.3 (its licence does not cover what is made
with it), skin and eyes in `tools/character/skin/` with numpy, scipy and pillow. No hair or skin pack, scan, photo or add-on was used; the only outside data is the CC0 head above.

```sh
blender -b --factory-startup -P tools/character/blender/hair_atlas.py            # game/body/data/textures/hair.png
blender -b --factory-startup -P tools/character/blender/hair.py                  # game/body/data/hair.bin, all styles, a few minutes
blender -b --factory-startup -P tools/character/blender/hair.py -- locs "bun"    # only these, the rest stays
uv run --with numpy,scipy,pillow tools/character/bake_skin.py                    # all skin and eye pictures, about two minutes
uv run --with numpy,scipy,pillow tools/character/bake_skin.py head               # only the head's; also: skin, hand, eye
```

| File | Bytes | SHA-256 |
|---|---|---|
| `game/body/data/hair.bin` | 1995996 | `1910d0427c0b8170ea9390e8c2926e63dc555e5628e7b58d21ce51c24e944e7d` |
| `game/body/data/textures/hair.png` | 3974425 | `28cb9ce173064dcf732270077308f1761e5348fcd36c2f28ba106fadaf2a9d7c` |
| `game/body/data/textures/skin_fine.png` | 1853012 | `2f251e2fd720c84659dc3571063c0051cc3ed5d22676af747bb6d51ec9e98ee9` |
| `game/body/data/textures/skin_grain.png` | 2066668 | `3ee55c0c9795a3a3aedcce8027ea9e48deb0438aa4cdf89880e8f29dc5d37afa` |
| `game/body/data/textures/skin_mottle.png` | 481017 | `a0c28e4a65d3f0bd2f733467c8091ae71816a7f12cc028c40f719f5fb5b6befe` |
| `game/body/data/textures/head_tone.png` | 933422 | `b859aeecdafd1a677632305e8cc0230167ae5951b91cf1ae47c2bc71b070cba6` |
| `game/body/data/textures/head_form.png` | 398021 | `3d5f98fcb27a2a82fffeb604f826268a1ed07261ee641b1bf3d65136324f9b54` |
| `game/body/data/textures/head_lines.png` | 69592 | `4eeb8ddb94a92fd6dde4591c4c27cc64cded59fe7f3e0b43042cb1963515a8e1` |
| `game/body/data/textures/hand.png` | 215006 | `29d74b55472158283b6824d69892b27a00277f0a5ae8287b6ebdbf560a75ba13` |
| `game/body/data/textures/eye.png` | 284841 | `35dcad9b89b1e408792154d0321bb1eccf1746ddeb318a70f27f957d3fcff8f5` |

- **Hair**: a script per kind (`short_hair.py`, `long_hair.py`, `tied_hair.py`, `coily_hair.py`, `woven_hair.py`; list in `styles.py`) grows guide lines from the scalp of the average head and turns them into strips with a baked strand
  picture. Fine hairs along the hairline soften the edge. `HairFit` lays the strips on the shaped head, keeps them out of
  skin and lets long hair lie on clothes; `Hairdresser` makes the surface. Length, volume, colour, root colour and grey are
  sliders. To change a style, edit its function and run `hair.py` with its name.
- The skin under hair and brows is tinted by one function, `under_hair` in `game/body/shaders/hair_on_skin.gdshaderinc`, called by the skin shader.
- `game/body/shaders/hair.gdshader` cuts strands with alpha to coverage after a depth prepass in Forward+, with a plain scissor in Compatibility.
- **Beards and brows** (`face_hair.py`) are made the same way. Stubble is painted by the skin shader. On coily hair the
  beard is coily too. **Lashes** (`Lashes.cs`) grow along the edge of the lids, whatever shape the eyes have.
- Hair and beard together have a limit (`Hairdresser.MostTriangles`); a very full pair loses some finer strips evenly.
- One draw holds all four. `Hairdresser.Simpler` 1 leaves out the finest strips, 2 keeps only the closed layer, for distance.
  Nothing chooses it by distance yet.
- **Skin** is painted by place on the average body, so it follows every shape, weight and age. Three pictures repeat over the
  whole body (net of fine furrows, pores, freckles, shaved hairs, uneven blood and pigment); three are the average head unrolled
  (blood, pigment, shine, pores; small relief, roundness and open sky; furrows).
- **No picture holds a skin colour.** Blood and pigment darken the person's own tone, so one set serves all tones. Each person's
  patches, freckles and moles lie elsewhere, by a number made from the record.
- **Light in skin**: the edge of a shadow is softened as far as light travels in skin, by how round the place is; red goes
  furthest. Two shines, a dry broad one and a thin sharper film, set by region.
- **Furrows** (`Wrinkles.cs`): what the years left, and what the face does now. Forehead, frown, nose, crow's feet and smile
  lines deepen with the same muscle groups that move the face, each side for itself.
- **Eyes**: an iris picture of threads without colour behind a clear front that bends the view, the shadow of the lids and
  lashes, small vessels in the white, flesh in the corner, and the line of tears.

## Controls are data

- `Schema.cs`: one row for each control, with a number that never changes, a page, a start value and the words at both
  ends. The creator, the record, the random people and the checks read these rows. The pages, the camera place of each and the
  marks for shaping by hand are rows too.
- `Pulls.cs`: which source shapes a control moves and how far; what is eased when many controls of a page pull at once.

To add a control: a row in each, and if the shape is not baked yet, a name in `tools/character/bake_body.py` and a new bake.

## The creator

Tabs for start, body, face, look and clothes; a page for each part, with the simple controls first and the rest under "More
detail"; a search over all of them. The camera goes to the open part. Each control and each page can be reset, a page can be
varied alone or locked against random changes, and paired controls can be split into left and right. Marks on the body and
face can be dragged with the mouse; Shift changes one side only.

## The record

`MAOC2.` and URL-safe text that holds only what differs from the average person: at most about 260 characters for the random
people in the checks, 557 with everything changed, eight marks and a full drawing. JSON is the readable form. `MAOC1.` codes still open:
`RecordV1.cs` turns them into the new entries. An entry a build does not know is refused, not dropped.
It holds only the look, no name or account. It has a version and a check value; an unknown version, unknown entry, value
out of range or damaged text is refused with a reason, never repaired silently. A code is shown first and applied
only when the player agrees. Looks must never change strength or reach.

## Limits stated and checked

- At most 80,000 triangles and 4 draws (skin, eyes, cloth, hair with beard, brows and lashes) for one character close up. **That is a close-up
  budget.** Hair has a simpler version for distance, body and clothes do not; many characters at once need them.
- Clothes cover the body: characters are drawn from eight sides without an engine, and pixels of skin, of a covered layer or
  of nothing are counted, at slider extremes in six outfits, standing and walking, and with every body
  control alone at both ends. The allowed remainders are a few pixels
  of 8 mm, chosen after measuring (`Limits` in `core/MAO.Character.Checks/Program.cs`). This finds faults; it does not prove a perfect
  fit. Not looked at: the lowest 12 cm of a long hem, what shows through the open front of a coat, and slider
  combinations outside the tested ones.
- Every hair, beard and brow style is laid on extreme heads and faces, and points deep in the skin or before an eye are counted
  (`core/MAO.Character.Checks/HairChecks.cs`). Not looked at: strips that cross each other, and hair in motion against cloth.
- Standing hands are outside skirts and coats, outlines widen downwards without a step, muscle and weight each do the same
  whatever the other is set to, and the ends of both are clearly apart (all measured in `core/MAO.Character.Checks/`).
- Building one person took 0.23 s in the median, 1.0 s at worst (shape alone 0.01 s), on the development machine while it
  was busy with other work. It happens in the background. That is no statement about the game.
- **Speed was not measured.** All pictures so far came from software rendering. The target (RTX 3050, 1080p, 60 pictures a
  second, many characters) is open.

## Clothes

Every garment is drafted as flat pattern pieces, sewn and hung on dress forms by Blender's cloth simulation, and baked. Folds
come from weight, cut and waistbands. Nothing is simulated in the game. All of it is our own work, made by the scripts in
`tools/character/dressing/`; no pattern, scan or model of anyone else was used.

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

1. *Forms.* Six bodies (`DressForms.cs`: feminine, masculine, thin, both full, strong) are written out by
   `checks -- --forms`. Each garment is drafted from the measures of each form (`drafts.py`), with the same triangles on all six
   (`pattern.py`), sewn (`sew.py`) and hung on the form, which stands still (`drape.py`). Boots and shoes are modelled round each foot
   instead (`boots.py`).
2. *Bake* (`bake.py`). Each point of the garment stores eight points of the body's own surface with fixed shares, chosen once, by
   distance, on the first form. For every form it stores one vector: where the point hung, less the shared average of those eight points, turned back
   from the stance into the rest pose. The fine surface and the drawn details (`relief.py`: stitches, plackets, pockets, ribs, eyelets) become one
   picture of slope and shadow per garment.
3. *In the game* (`Dresser.cs`). The person's body is measured at 13 places; each form gets a share by how near its measures
   are. A point of the garment is the average of its eight body points, as this person has them, plus the six stored vectors mixed by those shares. The fit
   slider scales only the part of the vector that stands off the body.
4. *Corrections.* The stored vectors are scaled by the person's height. A point that lies inside the body, or inside a garment already worn, is
   lifted along the body's normal, its neighbours a little less. How far the clothes worn so far stand off is remembered as one number per point
   of the body. Some places get room or are pressed by a formula in `Wardrobe.cs`: room for a step in skirts and coats and for a full knee in
   trousers; pressed are waistbands, trousers in boots, a shirt or skirt under a coat. The coat and skirt are pushed out in a wide bow, so that no shelf shows.
   For the cloak the girth of the dressed person, arms included, is measured per height (`Girth.cs`), and the cloak is lifted out of it.
   A belt is laid round the folds that are really there, and the cloth beside it is drawn in under it.
5. *Cut* (`SewnCloth.Cut`): hem and sleeve length cut the triangles; edges are then turned in to a rounded, thick border.
6. *Hidden parts* (`Cover.cs`): skin and inner clothes that lie further than 3 to 4.5 cm inside the edge of what covers them are not drawn; 5 cm
   more at swinging hems. The fronts of a coat, the front of a cloak and the top of trousers hide nothing, because they move away from what is below.
7. *Motion*: the garment has its own bone weights, baked from the skin near it, and moves by the ordinary skeleton. Trousers take theirs anew on each
   person, from the skin that lies nearest, because cloth on a full leg sags away from where it was sewn.

There is no cage, no inner or outer helper surface stored with a garment, no deformation of one garment by a cage of another, and no layering order
beyond the fixed order of dressing. **The method has not been checked by a lawyer against patents on layered clothing; that check is open before
any use in a product.** It sits behind `IGarmentFitter`, so it can be replaced.

**To add a garment**: write its pieces and seams in `drafts.py` (30 to 60 lines; `upper`, `sleeves`, `ring_band` do most of a top), give its cloth in the table
in `drape.py`, its drawn details in `relief.py`, add the name at the end of `ORDER` in `bake.py` and to `Wardrobe.Choice`, and a choice in `Schema`. Then:

```bash
export MAO_DRESSING=/some/work/folder        # not in git
dotnet run -c Release --project core/MAO.Character.Checks -- --forms $MAO_DRESSING/forms
blender -b --factory-startup -t 3 -P tools/character/dressing/drape.py -- shirt   # one to two minutes a form
blender -b --factory-startup -t 3 -P tools/character/dressing/boots.py
blender -b --factory-startup -t 3 -P tools/character/dressing/bake.py             # reads all that is there, writes game/body/data
```

While working, `checks -- --clothes` checks only clothes and `--all` prints every failure. The baked clothes take 2.6 MB, the pictures 0.6 MB.
SHA-256 of `game/body/data/clothes.bin`: `4cf3959ca6bced6fb10c049018619c62edce66863a55a245e893a206e375fd9a`.

## How the game uses it

See [game/body](../../game/body/README.md). A save holds the share code; sending the same code to other players would be enough to show
them, and a server would run the same validation. In first person the head is not drawn and the hands and sleeves are the same body.

## What needs an artist or more work

- **Hair**: brows and very short hair still show single strokes close up, the pony tail is a plain brush, curls, flat braids and
  locs are behind the straight styles, and hair does not move by itself. Volume does little to straight and braided styles, and
  length nothing to a bun.
- **Clothes**: folds are those of a person standing still; they turn with the bones and do not form anew when an arm lifts. Sleeves bunch
  hard in the armpit. One hood, lying down; it cannot be worn up. A tailor's eye for the cut is still missing.
  Rough close up: lapel points and the inner edge of coat fronts, the upper edge of the sole at the toes, the side folds of the cloak, trousers over
  the boot top on heavy legs, the seam down the front of skirt and robe. Checks do not test hands against a cloak.
- **Shapes**: some controls are quiet (ribcage width, back muscle, upper arm weight, back of the neck) and a few look alike
  (square jaw and wide chin). The edge of the underwear at the neckline is slightly jagged close up.
- **Hands and feet** have few controls, because the source has few shapes for them; there are none for nails.
- **Faces**: made from statistics, so real single features (a scar, a broken nose, a strong fold) need a hand. Speech is guessed
  from letters, not from sound. Teeth and tongue are the same for all people.
- **Motion**: idle and walk are simple formulas to judge shapes in motion, not animation. Cloth does not simulate.
- Distance versions of clothes, hats, jewellery and gloves do not exist.
