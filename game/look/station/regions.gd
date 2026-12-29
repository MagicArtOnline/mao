extends RefCounted
## How the station look paints and plants generated land. A new region is a row in REGIONS, a new ground a row in GROUNDS (in the
## order of the generator's Material); everything else (land_dress.gd, LandDress.cs, the shaders) only reads these rows.

## low, high: the two colours of the ground, between which a slow noise chooses. rough: how matt it is. strata: how much of it lies
## in ledges. relief: how strongly small shapes catch the light.
## near, far: clumps of low growth per square metre close to the viewer and beyond. tall: their height in metres, least and most.
## dry: 0 green to 1 straw. wide: how broad the blades are.
const GROUNDS := [
	{"name": "grass", "low": Color(0.415, 0.445, 0.30), "high": Color(0.605, 0.545, 0.385), "rough": 0.96, "strata": 0.0, "relief": 0.55, "near": 26.0, "far": 9.5, "tall": Vector2(0.16, 0.50), "dry": 0.5, "wide": 1.0},
	{"name": "heath", "low": Color(0.40, 0.355, 0.325), "high": Color(0.52, 0.49, 0.37), "rough": 0.97, "strata": 0.0, "relief": 0.8, "near": 12.0, "far": 5.0, "tall": Vector2(0.10, 0.30), "dry": 0.95, "wide": 1.3},
	{"name": "earth", "low": Color(0.45, 0.385, 0.325), "high": Color(0.57, 0.495, 0.415), "rough": 0.95, "strata": 0.0, "relief": 0.5, "near": 1.0, "far": 0.3, "tall": Vector2(0.08, 0.2), "dry": 0.8, "wide": 1.0},
	{"name": "mud", "low": Color(0.215, 0.205, 0.165), "high": Color(0.335, 0.325, 0.225), "rough": 0.42, "strata": 0.0, "relief": 0.45, "near": 7.0, "far": 3.6, "tall": Vector2(0.45, 1.25), "dry": 0.35, "wide": 1.7},
	{"name": "gravel", "low": Color(0.43, 0.415, 0.385), "high": Color(0.60, 0.58, 0.535), "rough": 0.85, "strata": 0.0, "relief": 0.8, "near": 0.6, "far": 0.2, "tall": Vector2(0.2, 0.5), "dry": 0.8, "wide": 1.0},
	{"name": "rock", "low": Color(0.40, 0.40, 0.405), "high": Color(0.56, 0.55, 0.53), "rough": 0.90, "strata": 1.0, "relief": 0.55, "near": 0.0, "far": 0.0, "tall": Vector2(0.1, 0.2), "dry": 1.0, "wide": 1.0},
	{"name": "glass", "low": Color(0.075, 0.105, 0.11), "high": Color(0.18, 0.265, 0.255), "rough": 0.13, "strata": 0.25, "relief": 0.35, "near": 0.0, "far": 0.0, "tall": Vector2(0.1, 0.2), "dry": 1.0, "wide": 1.0},
	{"name": "ash", "low": Color(0.315, 0.305, 0.30), "high": Color(0.47, 0.455, 0.44), "rough": 0.98, "strata": 0.0, "relief": 0.5, "near": 0.8, "far": 0.4, "tall": Vector2(0.15, 0.35), "dry": 1.0, "wide": 0.8},
]

## In the order of the generator's Region. water: the colour of deep water. tree, shrub, rock: what stands where the generator puts one,
## as a name of land_dress.gd's shapes. size: a factor on the generator's own size, least and most. lean: metres sideways per metre of
## height, down the wind. sink: metres under the ground.
const REGIONS := [
	{"name": "hills", "water": Color(0.17, 0.29, 0.30),
		"tree": {"shape": "conifer", "size": Vector2(0.95, 1.75), "lean": 0.0, "sink": 0.3},
		"shrub": {"shape": "bush", "size": Vector2(0.8, 1.7), "lean": 0.0, "sink": 0.1},
		"rock": {"shape": "boulder", "size": Vector2(0.9, 1.1), "lean": 0.0, "sink": 0.25}},
	{"name": "swamp", "water": Color(0.125, 0.115, 0.07),
		"tree": {"shape": "drowned", "size": Vector2(0.8, 1.5), "lean": 0.12, "sink": 0.3},
		"shrub": {"shape": "marsh_bush", "size": Vector2(0.7, 1.4), "lean": 0.0, "sink": 0.1},
		"rock": {"shape": "boulder", "size": Vector2(0.6, 0.9), "lean": 0.0, "sink": 0.3}},
	{"name": "ridge", "water": Color(0.15, 0.24, 0.30),
		"tree": {"shape": "conifer", "size": Vector2(0.55, 0.95), "lean": 0.42, "sink": 0.3},
		"shrub": {"shape": "bush", "size": Vector2(0.4, 0.8), "lean": 0.5, "sink": 0.1},
		"rock": {"shape": "slate", "size": Vector2(0.8, 1.5), "lean": 0.25, "sink": 0.3}},
	{"name": "glass", "water": Color(0.10, 0.27, 0.25),
		"tree": {"shape": "drowned", "size": Vector2(0.5, 0.8), "lean": 0.0, "sink": 0.3},
		"shrub": {"shape": "shards", "size": Vector2(0.3, 0.6), "lean": 0.0, "sink": 0.1},
		"rock": {"shape": "shards", "size": Vector2(0.7, 1.5), "lean": 0.0, "sink": 0.25}},
]
