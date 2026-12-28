extends RefCounted
## What a look may tune about the shared spell effects: colours, line weights, amounts. Shapes, timing, caps and the meaning of
## each effect are the same in every look, so a player reads magic the same way everywhere. Magic is the only strong colour.

## The brightest part of any light, and the dark edge under the waiting ring.
var core := Color("#fff4dc")
var rim := Color("#1a1420")
var mana := Color("#9a4dff")
var mana_edge := Color("#4a1fb0")
var heat := Color("#ff6a14")
## The outer edge of heat, where it has almost cooled.
var heat_edge := Color("#8a1c06")
var sense := Color("#f3e2a4")
var refused := Color("#6d6675")
## Push has no colour of its own; this is the ground where a look does not answer ground_tint().
var dust := Color("#b9a383")
var smoke := Color("#3b3836")
var steam := Color("#c9ccd0")
## Water squeezed out of the air by a pressure front.
var vapour := Color("#d5dbe2")
## Thickness of the travelling body of mana in metres.
var stream_width := 0.17
## Peak energy and reach of a magic light.
var light_energy := 1.8
var light_range := 3.0
## Extra brightness of light cores where the renderer keeps values above 1 (Forward+). Compatibility always uses 1.
var hdr_gain := 2.2
## How much light hides what is behind it, 0 to 1. A pale, bright look needs more, or its fire washes out.
var cover := 0.6
## How dark a hot surface chars under the shared effect. A look that draws the scorched surface itself sets 0.
var char_amount := 1.0
## How much loose matter a push lifts: 0 none, 1 normal.
var dust_amount := 1.0
