extends Node3D
## A body that can be shown, posed and dressed: all the game knows about a character's looks. What stands behind it can change (now
## traveller/traveller_body.gd), and nothing else has to. The skeleton must have the 53 named bones, look
## along +z and rest without rotation; body/motion/ moves it, whatever its height and build.

## The skeleton is another one now: whoever poses it has to ask for it again.
signal reshaped

## Null until something is worn.
func skeleton() -> Skeleton3D: return null

## Puts on the character a record describes. False when this body cannot; it then stays as it is.
func wear(_record: String) -> bool: return false

## How much of the body is seen: 1 all of it, 0 nothing. Its shadow stays whole.
func set_seen(_share: float) -> void: pass

## In first person only the shadow is there.
func set_shadow_only(_on: bool) -> void: pass

## Values the look gives to everything it lights (look/look.gd dress_character).
func give(_values: Dictionary) -> void: pass

## A value the materials were given last.
func given(_value: String) -> Variant: return null
func only_shadow() -> bool: return false

## What is drawn when it is close: triangles, and pieces with a material of their own.
func triangles() -> int: return 0
func draws() -> int: return 0
