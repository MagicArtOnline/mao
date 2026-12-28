extends RefCounted
## Every measured setup. A preset is BASE with some keys changed, so each segment differs from base
## in exactly what its name says.

const BASE := {
	"sdfgi": false, "sdfgi_half": false, "volfog": false, "ssao": false, "ssil": false,
	"contact": false, "soft": false, "ssr": false, "glow": false,
	"grass": 1.0, "taa": false, "fsr2": false, "magic": false,
	"shadow_size": 4096, "splits": 4,
}

const LOW := {"glow": true, "grass": 0.5, "fsr2": true, "shadow_size": 2048, "splits": 2}
const MEDIUM := {"glow": true, "ssao": true, "contact": true, "volfog": true, "fsr2": true}
const HIGH := {
	"sdfgi": true, "volfog": true, "ssao": true, "ssil": true, "contact": true, "soft": true,
	"ssr": true, "glow": true, "taa": true, "magic": false,
}

## [id, label, changes, time of day]
const SEGMENTS := [
	["base", "Base (sun and fire shadows, distance fog, no AA)", {}, "dusk"],
	["sdfgi", "+ SDFGI bounce light", {"sdfgi": true}, "dusk"],
	["sdfgi_half", "+ SDFGI at half resolution", {"sdfgi": true, "sdfgi_half": true}, "dusk"],
	["volfog", "+ volumetric fog", {"volfog": true}, "dusk"],
	["ssao", "+ SSAO", {"ssao": true}, "dusk"],
	["ssil", "+ SSIL", {"ssil": true}, "dusk"],
	["contact", "+ contact shadows", {"contact": true}, "dusk"],
	["soft", "+ soft shadows", {"soft": true}, "dusk"],
	["ssr", "+ screen-space reflections", {"ssr": true}, "dusk"],
	["glow", "+ glow", {"glow": true}, "dusk"],
	["grass_0", "grass off", {"grass": 0.0}, "dusk"],
	["grass_50", "grass 50 %", {"grass": 0.5}, "dusk"],
	["grass_200", "grass 200 %", {"grass": 2.0}, "dusk"],
	["taa", "+ TAA", {"taa": true}, "dusk"],
	["fsr2", "+ FSR2 quality (67 % scale)", {"fsr2": true}, "dusk"],
	["magic", "+ 1500 magic particles, 4 lights", {"magic": true}, "dusk"],
	["low", "LOW preset", LOW, "dusk"],
	["medium", "MEDIUM preset", MEDIUM, "dusk"],
	["high", "HIGH preset, native", HIGH, "dusk"],
	["high_fsr2", "HIGH preset with FSR2 quality", {"_from": "high", "taa": false, "fsr2": true}, "dusk"],
	["high_morning", "HIGH preset, clear morning", {"_from": "high"}, "morning"],
	["base_again", "Base again (drift check)", {}, "dusk"],
]


static func resolve(changes: Dictionary) -> Dictionary:
	var out := BASE.duplicate()
	if changes.get("_from", "") == "high":
		out.merge(HIGH, true)
	for k in changes:
		if k != "_from":
			out[k] = changes[k]
	return out


static func by_id(id: String) -> Dictionary:
	for s in SEGMENTS:
		if s[0] == id:
			return resolve(s[2])
	return {}
