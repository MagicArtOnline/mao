extends RefCounted
## Every number of what the player looks at: when a name appears (scripts/gaze.gd, lab.gd) and how a reading looks
## (scripts/inspect.gd, look/reading/grey_world.gd). Change them here and nowhere else.

# ------------------------------------------------------------------ names and key prompts
## Seconds of steady looking before the name and the keys appear. A glance that sweeps over a thing is shorter than this.
const DWELL := 0.22
## Seconds the name stays when the crosshair slips off into nothing, so that an edge does not make it blink.
const LINGER := 0.20
const FADE_IN := 0.14
const FADE_OUT := 0.22
## How far away a name can be: metres for the smallest thing, and more for each metre the thing is wide, never beyond NAME_FAR.
const NAME_NEAR := 5.0
const NAME_PER_METRE := 2.0
const NAME_FAR := 12.0
## A crosshair this many degrees beside a thing still means it, when nothing else is under it.
const TOLERANCE := 1.1
const TOLERANCE_RAYS := 8

static func name_range(size: Vector3) -> float:
	return minf(NAME_NEAR + NAME_PER_METRE * size[size.max_axis_index()], NAME_FAR)

# ------------------------------------------------------------------ the reading
## Seconds for the grey to run out to the sky, and for the colour to come back.
const DRAIN := 0.95
const RETURN := 0.70
## The same with calm effects (F4): no wave, the whole picture changes slowly at once.
const CALM_DRAIN := 0.6
const CALM_RETURN := 0.5
## Seconds for the panel and the light on the thing.
const ATTEND := 0.35
## Metres the wave runs; everything further away changes with the last of it. The power makes it leave the thing slowly.
const WAVE_FAR := 95.0
const WAVE_POWER := 2.8
## The light that shows the form of what is read: strength for each renderer, colour, and where it stands from the viewer (degrees).
const LAMP_ENERGY := 0.85
const LAMP_ENERGY_COMPATIBILITY := 0.34
const LAMP_COLOR := Color(1.0, 0.95, 0.88)
const LAMP_SIDE := 38.0
const LAMP_UP := 30.0
## How strongly the fine relief of each material shows, and how large its grain is in metres.
const RELIEF := {"stone": [1.0, 0.011], "wood": [0.7, 0.006], "metal": [0.4, 0.004], "clay": [0.6, 0.005], "cloth": [0.8, 0.004],
	"plant": [0.3, 0.003], "earth": [1.0, 0.007], "crystal": [0.2, 0.004]}
## Rings at the touched place: how many for each warmth, so that their number says it as well as their colour. Unknown is one broken ring.
const RINGS := {"cool": 1, "warm": 2, "hot": 3, "": 1}
## Size of the smallest ring as a share of the distance to it.
const RING_SIZE := 0.027

## How far the wave has run, 0..WAVE_FAR, for a progress of 0..1.
static func wave_reach(progress: float) -> float:
	return pow(progress, WAVE_POWER) * WAVE_FAR
