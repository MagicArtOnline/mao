extends RefCounted
## The interface's own icons: pen-line drawings on a 24-unit grid, one stroke weight, round caps. They are SVG text written
## for this project and rasterised by the engine at the size the screen needs. White, so the user of an icon tints it.
const PATHS := {
	# actions
	"heat": "<path d='M12 3c.6 3.4 5.6 5.6 5.6 11a5.6 5.6 0 0 1-11.2 0c0-2.3 1.2-3.7 2.3-4.9.3 1.5 1 2.4 1.9 2.8C10.300 8.700 10.500 5.600 12 3z'/><path d='M12 19.500c-1.500 0-2.400-1-2.400-2.300 0-1.500 1.400-2.200 2.400-3.700 1 1.500 2.400 2.200 2.400 3.700 0 1.300-.9 2.300-2.400 2.300z'/>",
	"push": "<path d='M3 12h11.500M10.500 7.500 15 12l-4.500 4.500'/><path d='M18 5.500c1.600 1.900 2.400 4.100 2.400 6.500s-.8 4.600-2.400 6.500'/><path d='M3 7.500h3.500M3 16.500h3.500'/>",
	"both": "<path d='M8 4c.4 2.500 4 4.200 4 8.200a4 4 0 0 1-8 0c0-1.700.9-2.700 1.700-3.600.2 1.100.7 1.700 1.300 2C6.800 8.200 7 6 8 4z'/><path d='M4 20h14.500M15 16.500l3.500 3.500-3.500 3.500' transform='translate(0 -1.500)'/><path d='M16 6.500h5M18.500 4v5'/>",
	"dig": "<path d='M14.500 9.500 20 4M18 2.500l3.500 3.500'/><path d='M14.500 9.500l-2.200-1.300c-3 .6-6.500 3.600-8.300 11.800 8.200-1.800 11.200-5.300 11.800-8.300z'/><path d='M4 20l6-6'/>",
	"fill": "<path d='M12 11.500l7 3.500-7 3.500L5 15z'/><path d='M5 15v3.500L12 22l7-3.500V15'/><path d='M12 2v6.500M9 5.800l3 3 3-3'/>",
	# state
	"mana": "<path d='M12 3c2.800 4 5.500 6.900 5.500 10.800a5.500 5.500 0 0 1-11 0C6.500 9.900 9.200 7 12 3z'/><path d='M9.300 14.200a2.800 2.800 0 0 0 2.300 2.600'/>",
	"material": "<path d='M12 3l8 4.300v9.400L12 21l-8-4.300V7.300z'/><path d='M4 7.300l8 4.200 8-4.200M12 11.500V21'/>",
	"ok": "<path d='M4.500 12.800 9.600 18 19.500 6.500'/>",
	"refused": "<path d='M6 6l12 12M18 6 6 18'/>",
	"warning": "<path d='M12 4 21 19.500H3z'/><path d='M12 10v4.500M12 17v.2'/>",
	"info": "<circle cx='12' cy='12' r='8.500'/><path d='M12 11v5.500M12 7.600v.2'/>",
	"mouse_left": "<rect x='6' y='3' width='12' height='18' rx='6'/><path d='M12 3v7H6'/><path d='M8.500 7.500h1' stroke-width='3'/>",
	"mouse_right": "<rect x='6' y='3' width='12' height='18' rx='6'/><path d='M12 3v7h6'/><path d='M14.500 7.500h1' stroke-width='3'/>",
	# toolbar and fields
	"journal": "<path d='M5 4.500C7.500 3.500 10 3.700 12 5c2-1.300 4.500-1.500 7-.5V19c-2.500-1-5-.8-7 .5-2-1.300-4.500-1.500-7-.5z'/><path d='M12 5v14.500M7.500 8.500l2 .3M7.500 11.500l2 .3M14.500 8.800l2-.3'/>",
	"undo": "<path d='M8.500 5 4 9.500 8.500 14'/><path d='M4 9.500h9.500a5 5 0 0 1 0 10H9'/>",
	"redo": "<path d='M15.500 5 20 9.500 15.500 14'/><path d='M20 9.500h-9.500a5 5 0 0 0 0 10H15'/>",
	"new": "<path d='M6 3.500h8l4 4v13H6z'/><path d='M12 10v7M8.500 13.500h7'/>",
	"save": "<path d='M12 3.500v10M8 9.800l4 4 4-4'/><path d='M4.500 15v5h15v-5'/>",
	"load": "<path d='M12 14V4M8 7.700l4-4 4 4'/><path d='M4.500 15v5h15v-5'/>",
	"close": "<path d='M6.500 6.500l11 11M17.500 6.500l-11 11'/>",
	"step": "<path d='M6 5l8 7-8 7z'/><path d='M18 5v14'/>",
	"chevron": "<path d='M7 10l5 5 5-5'/>",
	"up": "<path d='M7 14.500l5-5 5 5'/>",
	"down": "<path d='M7 9.500l5 5 5-5'/>",
	"switch_on": "<rect x='2.500' y='6.500' width='19' height='11' rx='5.500'/><circle cx='16' cy='12' r='2.800' fill='white'/><path d='M6.500 12h3'/>",
	"switch_off": "<rect x='2.500' y='6.500' width='19' height='11' rx='5.500'/><circle cx='8' cy='12' r='2.800'/>",
	"hand": "<path d='M7.500 13V6.700a1.400 1.400 0 0 1 2.800 0V11M10.300 10.500V4.800a1.400 1.400 0 0 1 2.800 0v5.700M13.100 10.500V5.700a1.400 1.400 0 0 1 2.800 0v5.800M15.900 11.500V8a1.400 1.400 0 0 1 2.800 0v6.500c0 3.600-2.300 6-5.700 6-2.800 0-4.100-1.200-5.500-3.400l-2.700-4.200c-.8-1.400 1-2.600 2.100-1.400L7.500 13'/>",
	"throw": "<circle cx='17.500' cy='7' r='2.800'/><path d='M3.500 19c1.500-5.500 5-9.300 10-11M8 20c1-3 2.700-5.300 5-6.800' stroke-dasharray='2.600 2.800'/>",
	# what is found (scripts/findings.gd)
	"ember": "<path d='M12 3.500c.6 3.200 4.500 4.600 4.500 9a4.500 4.500 0 0 1-9 0c0-2 .9-3 1.700-4 .5 1 1 1.500 1.500 1.600.3-2.300.3-4.400 1.300-6.600z'/><path d='M4.500 20.500h15M4 9.500l-1-1M20 9.500l1-1M19 5l.500-1.200'/>",
	"thermometer": "<path d='M9.500 14.200V5.500a2.500 2.500 0 0 1 5 0v8.700a4.200 4.200 0 1 1-5 0z'/><path d='M12 9v7.500'/><circle cx='12' cy='17.500' r='1'/>",
	"calm": "<circle cx='12' cy='6' r='2.500'/><path d='M12 10.500c-3 0-4 2.500-4.300 5L4 18.500c2.500 1.700 5 1 8-.500 3 1.500 5.500 2.200 8 .500l-3.700-3c-.300-2.500-1.300-5-4.300-5z'/>",
	"land": "<path d='M2.500 19 9 7l4 7 2.500-4 6 9z'/><path d='M7.300 10.200 9 11.500l1.500-1.300'/><circle cx='17.500' cy='5.500' r='1.700'/>",
	"spring": "<path d='M12 3c-3 4.200-4.300 6.200-4.300 8.500a4.300 4.300 0 0 0 8.600 0C16.300 9.200 15 7.200 12 3z'/><path d='M3 18.500c1.500-1.300 3-1.300 4.500 0s3 1.300 4.500 0 3-1.300 4.500 0 3 1.300 4.500 0'/>",
	# sections of the game screen
	"bag": "<path d='M5 9.500h14l-.8 9a2 2 0 0 1-2 1.800H7.800a2 2 0 0 1-2-1.800z'/><path d='M5 9.500C5 5.500 8 4 12 4s7 1.500 7 5.500'/><path d='M9.500 9.500v4.200h5V9.500M12 13.700v1.800'/>",
	"person": "<circle cx='12' cy='7' r='3.500'/><path d='M5 20.500c.3-5 2.800-7.500 7-7.500s6.700 2.500 7 7.500'/><path d='M9.300 13.600 12 17l2.700-3.400'/>",
	"spellbook": "<path d='M6 3.500h11.500v14H7.500A2 2 0 0 0 5.500 19.500V5a1.500 1.500 0 0 1 .5-1.500z'/><path d='M5.500 19.500a1.500 1.500 0 0 0 1.500 1.500h10.500v-3.500'/><path d='M11.800 6.500c.3 2 2.700 2.700 2.700 5a2.700 2.700 0 0 1-5.400 0c0-1.500 1-2 1.600-2.800.3-.6.900-1.200 1.100-2.200z'/>",
	"padlock": "<rect x='6' y='11' width='12' height='9' rx='1.500'/><path d='M8.500 11V8a3.500 3.500 0 0 1 7 0v3'/>",
	# spell steps
	"start": "<path d='M6 21V4'/><path d='M6 4.500c4-2 7 2 12 0v8c-5 2-8-2-12 0'/>",
	"when": "<path d='M12 21v-7M12 14 5.500 7.500M12 14l6.500-6.500'/><path d='M5.200 11.500v-4h4M18.800 11.500v-4h-4'/>",
	"wait": "<path d='M6.500 3.500h11M6.500 20.500h11'/><path d='M8 3.500c0 5 3 6 4 8.500 1-2.500 4-3.500 4-8.500M8 20.500c0-5 3-6 4-8.500 1 2.500 4 3.500 4 8.500'/>",
	"repeat": "<path d='M5 11a7 7 0 0 1 12.500-3.500M19 13a7 7 0 0 1-12.500 3.500'/><path d='M18 3.500v4.300h-4.300M6 20.500v-4.300h4.300'/>",
	"find": "<circle cx='10.500' cy='10.500' r='6'/><path d='M15 15l5.500 5.500M10.500 8v5M8 10.500h5'/>",
	"read": "<path d='M10 13.500V5.500a2.200 2.200 0 0 1 4.400 0v8a4 4 0 1 1-4.400 0z'/><path d='M12.200 9.500v7.300M17.500 6h2.500M17.500 9.500h1.500M17.500 13h2.500'/>",
	"const": "<path d='M4 12l7-7.500h8.500V13L12 20.500z'/><circle cx='15.800' cy='8.200' r='1.300'/>",
	"compare": "<path d='M12 4v16M7.500 20h9M5 7h14'/><path d='M5 7l-2.500 6h5zM19 7l-2.500 6h5z'/>",
	"channel": "<circle cx='5.500' cy='18.500' r='2'/><circle cx='18.500' cy='5.500' r='2'/><path d='M7.500 18.500H14a3 3 0 0 0 0-6h-4a3 3 0 0 1 0-6h6.500'/>",
	"anchor": "<circle cx='12' cy='5.500' r='2'/><path d='M12 7.500V21M8 11h8M4.500 14c.5 4 3.500 6.500 7.500 7 4-.5 7-3 7.500-7'/>",
	"remember": "<path d='M7 3.500h10V20.500l-5-4-5 4z'/><path d='M12 7v5M9.800 10l2.200 2.200L14.200 10'/>",
	"recall": "<path d='M7 3.500h10V20.500l-5-4-5 4z'/><path d='M12 12.200v-5M9.800 9.200 12 7l2.200 2.200'/>",
	"blank": "",
	"node": "<rect x='5' y='5' width='14' height='14' rx='2'/>",
}
static var _cache := {}

static func has(icon_name: String) -> bool:
	return PATHS.has(icon_name)

## The icon at size pixels (in the 1280x720 layout; the engine draws it sharper on larger windows). tint is for the few
## controls that ignore their icon colour (SpinBox); everyone else tints the white icon.
static func get_icon(icon_name: String, size: float, stroke: float, tint := Color.WHITE) -> Texture2D:
	var key := "%s/%s/%s/%s" % [icon_name, size, stroke, tint.to_html()]
	if not _cache.has(key):
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#%s' stroke-width='%s' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % [tint.to_html(false), stroke, PATHS.get(icon_name, PATHS.node)]
		_cache[key] = DPITexture.create_from_string(svg, size / 24.0)
	return _cache[key]
