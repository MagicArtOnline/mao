extends RefCounted
## How each kind of deed the core knows (MAO.Core DeedKinds) is named and drawn. The words are in the text table: "found_<kind>" over
## a finding, "deed_<kind>" for the thing itself with its subject as "subject_<id>".
const Text = preload("res://scripts/workbench_text.gd")
const ICONS := {"heat": "heat", "hot": "ember", "push": "push", "read": "thermometer", "shape": "dig", "calm": "calm", "land": "land", "place": "spring"}
## Kinds that are told large, in the middle of the picture.
const GREAT := ["land", "place"]

static func icon(kind: String) -> String: return ICONS.get(kind, "ok")
static func caption(kind: String) -> String: return Text.t("found_" + kind)
static func title(kind: String, subject: String) -> String: return _first_up(Text.t("deed_" + kind, [Text.t("subject_" + subject)]))
static func place(id: String) -> String: return _first_up(Text.t("subject_" + id)) if id != "" else ""

static func _first_up(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)
