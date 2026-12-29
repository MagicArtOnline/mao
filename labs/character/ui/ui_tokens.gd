extends RefCounted
## The design tokens of the interface: colours, corner radius, line weight and grain. Every control in ui/ is drawn from
## these, so a look restyles the whole interface by returning a changed copy from ui_tokens() (look/look.gd), never by
## writing its own HUD. The defaults are the "field journal": dark ink plates with a brass hairline over the world, paper
## cards on the workbench. They are tuned to stay readable over bright and dark scenes, not to one look.
##
## Placeholder presentation, not a decided art direction.

## Ink: the dark plates drawn over the world and the desk behind the workbench.
var ink := Color(0.066, 0.075, 0.088, 0.84)
var desk := Color("#15181c")
var raised := Color("#262b31")
var text := Color("#eee6d6")
var text_dim := Color("#b3a994")
## Brass: structure and selection.
var line := Color("#8f7649")
var accent := Color("#e2bd74")
## Paper: tags, key caps and the workbench cards.
var paper := Color("#ddd2ba")
var paper_raised := Color("#ebe3d0")
var paper_line := Color("#9c8a68")
var paper_text := Color("#29241d")
var paper_dim := Color("#655a48")
## Meaning. Never the only signal: an icon, a shape or a word always goes with it.
var mana := Color("#5da9cf")
var refused := Color("#e0785a")
var refused_paper := Color("#a43c22")
var good := Color("#a9bf83")
var good_paper := Color("#4d6a2f")
## Categories of spell steps (icon and heading say the same).
var categories := {
	"flow": Color("#59636f"),
	"observe": Color("#2f6b7b"),
	"act": Color("#a14d28"),
	"memory": Color("#655189"),
}
## Shape.
var radius := 4
var line_width := 1.0
var icon_stroke := 1.6
## Strength of the paper and metal grain (0 none) and the size of one grain in pixels (above 1 gives a pixel look).
var grain := 0.75
var grain_size := 1
