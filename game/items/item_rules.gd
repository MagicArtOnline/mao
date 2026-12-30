extends RefCounted
## The numbers of handling things that are the scene's and not the core's (those are in Tunables.cs). All are lab values.
## The nearest thing in front of the character can be taken without aiming at it: metres from the feet, and the widest angle to the side.
const NEAR := 1.9
const NEAR_COSINE := 0.35
## Seconds until the hand closes round a thing, and until it is in the bag: the times of the body's own "pick_up" (body/motion/Deeds.cs).
const REACH_SECONDS := 0.34
const FLIGHT_SECONDS := 0.42
## How far from the middle of his body the hand takes a thing up (m); to one that lies further he steps, at this share of his walk, where
## nothing higher than this (m) lies in the way.
const ARM := 0.65
const STEP_PACE := 0.8
const STEP_OVER := 0.35
## Seconds until the hands are on the ground with a thing that is put down ("put_down" of the body), and before one's own eyes.
const LAY_SECONDS := 0.41
const LAY_FIRST := 0.24
## Seconds until the blade is in the ground, and until the earth is off the blade ("cut" and "fill" of the body, held_tool.gd).
const DIG_SECONDS := 0.19
const FILL_SECONDS := 0.29
## Before one's own eyes no hand is seen reaching, so nothing waits for it.
const REACH_FIRST := 0.10
## The share of the flight after which the thing lies in the hand, and where the bag hangs, from the middle of the body.
const IN_HAND := 0.35
const BAG := Vector3(0.20, -0.02, 0.05)
## Metres from the eyes that ground is worked at: further than a hand reaches (Model.TOUCH_RANGE), because the spade is a metre long. So the
## back of a hole just dug can be dug from the same place.
const SPADE_REACH := 3.4
## Metres per second a thing is thrown with, and the most for a heavy one: this many kilogram metres per second.
const THROW := 10.0
const THROW_IMPULSE := 9.0
## How far these are tipped over when they are put down; the others stand as they are drawn.
const LAID := {"spade": PI * 0.5, "herb": PI * 0.45}
## Things nearer than this to a change of the ground wake up and fall.
const WAKE := 4.0
## Time runs this much slower while the tool wheel is open; the world does not stop for it.
const WHEEL_TIME := 0.25
## A shorter press of the wheel's key changes between the last two tools.
const TAP_SECONDS := 0.18
const SLIDE := {"stone": 0.8, "wood": 0.7, "plant": 0.9, "clay": 0.95, "earth": 1.0, "crystal": 0.5, "metal": 0.6}
