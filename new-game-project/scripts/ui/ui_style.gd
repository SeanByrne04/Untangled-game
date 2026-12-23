class_name UiStyle
extends RefCounted
## Shared look for menus and panels: flat minimal, rounded, bold colours (design.md).

const TEXT: Color = Color("#222222")
const MUTED: Color = Color("#5f5f5f")
const CARD: Color = Color("#ffffff")
const BOARD: Color = Color("#f6f5f2")
const PRIMARY: Color = Color("#3e7bfa")
const NEUTRAL: Color = Color("#e9e6df")
## Smallest tap target in viewport px: 48 dp on a ~410 dp wide phone (720 px wide view).
const MIN_TAP: float = 88.0
const DIM: Color = Color(0.1, 0.1, 0.1, 0.35)


static func button(text: String, pos: Vector2, size: Vector2, bg: Color = NEUTRAL, fg: Color = TEXT, font_size: int = 38) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, fg)
	b.add_theme_color_override("font_disabled_color", fg.lerp(bg, 0.35))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		match state:
			"hover":
				box.bg_color = bg.darkened(0.08)
			"pressed":
				box.bg_color = bg.darkened(0.16)
			"disabled":
				box.bg_color = bg.lerp(Color.WHITE, 0.45)
			_:
				box.bg_color = bg
		box.set_corner_radius_all(int(minf(size.y * 0.25, 24.0)))
		b.add_theme_stylebox_override(state, box)
	return b


static func label(text: String, pos: Vector2, size: Vector2, font_size: int, color: Color = TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.position = pos
	l.size = size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func card_box(radius: int = 28) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = CARD
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0, 0, 0, 0.18)
	box.shadow_size = 18
	return box
