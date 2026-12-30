extends RefCounted
## The pictures of the things, by kind: the real shapes, rendered by tools/screenshot/item_icons.gd and kept in ui/items/. "" is the empty hand.
const FOLDER := "res://ui/items/%s.png"
static var _cache := {}

static func of(kind: String) -> Texture2D:
	if not _cache.has(kind):
		var path := FOLDER % (kind if kind != "" else "unknown")
		_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	return _cache[kind]
