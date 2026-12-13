class_name Look
extends RefCounted
## The equipped cosmetics as the renderer, pins and board read them. Game sets these from
## Progress (Look.apply); tests and tools leave the defaults (the Clean board, classic
## ropes and pins). Game logic never reads this.

const BOARDS: Dictionary = {
	"board_clean": {"bg": Color("#f6f5f2"), "text": Color("#333333"), "grain": false},
	"board_paper": {"bg": Color("#eee3cc"), "text": Color("#4a3b25"), "grain": true},
	"board_pastel": {"bg": Color("#fbeef5"), "text": Color("#5a3d52"), "grain": false},
	"board_neon": {"bg": Color("#16161f"), "text": Color("#e8e8ff"), "grain": false},
}

static var board: Color = Color("#f6f5f2")
static var text: Color = Color("#333333")
static var paper_grain: bool = false
static var rope_style: String = "rope_classic"
static var pin_skin: String = "pin_classic"
static var win_effect: String = "win_confetti"


static func apply(progress: Progress) -> void:
	var b: Dictionary = BOARDS.get(Cosmetics.equipped("board", progress), BOARDS["board_clean"])
	board = b["bg"]
	text = b["text"]
	paper_grain = b["grain"]
	rope_style = Cosmetics.equipped("rope", progress)
	pin_skin = Cosmetics.equipped("pin", progress)
	win_effect = Cosmetics.equipped("win", progress)


static func reset() -> void:
	board = BOARDS["board_clean"]["bg"]
	text = BOARDS["board_clean"]["text"]
	paper_grain = false
	rope_style = "rope_classic"
	pin_skin = "pin_classic"
	win_effect = "win_confetti"


## A rope's outline colour in the equipped rope style.
static func outline(c: Color) -> Color:
	match rope_style:
		"rope_soft":
			return c.darkened(0.12)
		"rope_glow":
			return Color(c.lightened(0.55), 0.85)
		_:
			return c.darkened(0.4)
