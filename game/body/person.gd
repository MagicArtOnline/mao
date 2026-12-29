extends RefCounted
## Who the player's character is, as text: the share code of the creator (core/MAO.Character RecordFormat, which names its own version).
## A world save carries the code of its character; the last one made is also kept beside the settings, for the next new world.
const CharacterView = preload("res://body/figure/CharacterView.cs")
const FILE := "user://mao-character.cfg"
const VERSION := 1
## Who a player is who never made anybody, and in every world saved before characters could be made.
const DEFAULT := "MAOC2.A014LRFLwbQTtG5URHRwq2oRTyFuElSPUmKCUQBSBCgRAWEOEVAxAzKqWvD_8P_zQhkOPGFuAAAAtoY"

## Why a text is no character this build can show; "" when it is one.
static func refusal(code: String) -> String: return CharacterView.Refusal(code)

## The character made last, or the default one. A file of a newer build, or one that is damaged, is left alone and not used.
static func last() -> String:
	var config := ConfigFile.new()
	if config.load(FILE) != OK or config.get_value("file", "version", 0) != VERSION: return DEFAULT
	var code: Variant = config.get_value("character", "code", "")
	return code if code is String and refusal(code) == "" else DEFAULT

static func remember(code: String) -> void:
	var config := ConfigFile.new()
	config.set_value("file", "version", VERSION)
	config.set_value("character", "code", code)
	if config.save(FILE) != OK: push_warning("could not keep the character for the next world")
