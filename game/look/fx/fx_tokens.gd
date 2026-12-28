extends RefCounted
## What a look may tune about the shared spell effects: colours, line weights, amounts. Shapes, timing, caps and the meaning of
## each effect are the same in every look, so a player reads magic the same way everywhere. Magic is the only strong colour.

## Light line and dark edge that every effect carries, so it reads on pale and on dark ground, and in greyscale.
var core := Color("#fff4dc")
var rim := Color("#1a1420")
var mana := Color("#b25cff")
var heat := Color("#ff7a1f")
## The outer edge of heat, where it has almost cooled.
var heat_edge := Color("#7a2c18")
var sense := Color("#f6e58a")
var refused := Color("#77707c")
## Push has no colour of its own; this is the ground where a look does not answer ground_tint().
var dust := Color("#b9a383")
## Full width of a strand's coloured body in metres, and the least it may shrink to on screen (pixels at 720 lines).
var strand_width := 0.019
var strand_min_pixels := 2.6
## Soft violet air around a strand, 0 to 1. Bright looks want little, dusk wants more.
var halo := 0.22
## Peak energy and reach of a magic light.
var light_energy := 1.1
var light_range := 3.2
## Extra brightness of light cores where the renderer keeps values above 1 (Forward+). Compatibility always uses 1.
var hdr_gain := 1.7
## How much loose matter a push lifts: 0 none, 1 normal.
var dust_amount := 1.0
