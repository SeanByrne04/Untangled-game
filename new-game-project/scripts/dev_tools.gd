class_name DevTools
extends Control
## Developer panel (debug builds only): play any level, reload it, replay or record its
## solution, change game speed, and open the level editor (DevEditor). F1 or the DEV button
## shows and hides it. See docs/dev.md.

const FONT_SIZE: int = 20
const SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0]
## Recorded drags keep a point at least this far (px) from the last one.
const REC_SPACING: float = 40.0

var level: Level
var editor: DevEditor

var _panel: PanelContainer
var _status: Label
var _spin: SpinBox
var _edit_rows: Array[Control] = []
var _tool_buttons: Array[Button] = []
var _pin_options: Array[OptionButton] = []
var _type_option: OptionButton
var _name_edit: LineEdit
var _rec_button: Button
var _speed: int = 2
var _run_id: int = 0
var _rec: bool = false
var _rec_steps: Array[Dictionary] = []
var _rec_pin: Pin
var _rec_path: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dev: Button = _button("DEV", toggle_panel)
	dev.position = Vector2(4, 96)
	add_child(dev)

	_panel = PanelContainer.new()
	# A CanvasLayer gives its Controls no size, so the panel sits itself along the screen's bottom edge.
	var screen: Vector2 = get_viewport_rect().size
	_panel.custom_minimum_size.x = screen.x
	_panel.minimum_size_changed.connect(_panel.reset_size, CONNECT_DEFERRED)
	_panel.resized.connect(func() -> void: _panel.position = Vector2(0.0, screen.y - _panel.size.y))
	_panel.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.92)
	style.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var rows: VBoxContainer = VBoxContainer.new()
	_panel.add_child(rows)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", FONT_SIZE)
	_status.add_theme_color_override("font_color", Color.BLACK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status)

	var play: HFlowContainer = _row(rows)
	play.add_child(_button("<", func() -> void: _go(level.level_index - 1)))
	_spin = SpinBox.new()
	_spin.min_value = 1
	_spin.rounded = true
	_spin.get_line_edit().add_theme_font_size_override("font_size", FONT_SIZE)
	play.add_child(_spin)
	play.add_child(_button("Go", func() -> void: _go(int(_spin.value) - 1)))
	play.add_child(_button(">", func() -> void: _go(level.level_index + 1)))
	play.add_child(_button("Reload file", func() -> void: _go(level.level_index)))
	play.add_child(_button("Restart", func() -> void:
		_run_id += 1
		level.reset_level()))
	play.add_child(_button("Solve", _solve))
	_rec_button = _button("Rec", _toggle_record)
	play.add_child(_rec_button)

	var tools: HFlowContainer = _row(rows)
	tools.add_child(_button("Edit", _toggle_edit))
	tools.add_child(_button("Overlay (F3)", level.overlay.toggle))
	var speed: Button = _button("Speed x1", Callable())
	speed.pressed.connect(func() -> void:
		_speed = (_speed + 1) % SPEEDS.size()
		Engine.time_scale = SPEEDS[_speed]
		speed.text = "Speed x%s" % str(SPEEDS[_speed]))
	tools.add_child(speed)
	tools.add_child(_button("Stress (F4)", level.toggle_stress_layout))

	_build_edit_rows(rows)
	editor.changed.connect(_refresh)
	_say("Level files are read from res://levels/, in file-name order.")


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _build_edit_rows(rows: VBoxContainer) -> void:
	var tools: HFlowContainer = _row(rows)
	var group: ButtonGroup = ButtonGroup.new()
	for t in ["Select", "Slot", "Stud", "Rope", "Crossing"]:
		var b: Button = _button(t, Callable())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t == "Select"
		var which: int = _tool_buttons.size()
		b.pressed.connect(func() -> void:
			editor.tool = which as DevEditor.Tool
			editor.queue_redraw())
		_tool_buttons.append(b)
		tools.add_child(b)
	var colors: OptionButton = _option(LevelData.COLORS.keys())
	colors.item_selected.connect(func(i: int) -> void: editor.color = colors.get_item_text(i))
	tools.add_child(colors)

	var rope: HFlowContainer = _row(rows)
	for end in 2:
		var pin: OptionButton = _option(LevelData.PIN_TYPES)
		pin.item_selected.connect(func(i: int) -> void: editor.set_rope_pin(end, pin.get_item_text(i)))
		_pin_options.append(pin)
		rope.add_child(pin)
	_type_option = _option(["normal", "elastic", "ghost"])
	_type_option.item_selected.connect(func(i: int) -> void: editor.set_rope_type(_type_option.get_item_text(i)))
	rope.add_child(_type_option)
	rope.add_child(_button("Simplify", editor.simplify_selected))
	rope.add_child(_button("Delete rope", editor.delete_selected))

	var file: HFlowContainer = _row(rows)
	file.add_child(_button("Test / Edit", func() -> void: editor.set_testing(not editor.testing)))
	file.add_child(_button("Save", _save))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "level_000_name"
	_name_edit.custom_minimum_size.x = 220
	_name_edit.add_theme_font_size_override("font_size", FONT_SIZE)
	file.add_child(_name_edit)
	file.add_child(_button("Save as", _save_as))
	file.add_child(_button("New", _new_level))
	_edit_rows = [tools, rope, file]
	for r in _edit_rows:
		r.visible = false


func _row(parent: Control) -> HFlowContainer:
	var row: HFlowContainer = HFlowContainer.new()
	parent.add_child(row)
	return row


func _button(text: String, on_press: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", FONT_SIZE)
	b.custom_minimum_size.y = 40.0
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


func _option(items: Array) -> OptionButton:
	var o: OptionButton = OptionButton.new()
	o.add_theme_font_size_override("font_size", FONT_SIZE)
	o.get_popup().add_theme_font_size_override("font_size", FONT_SIZE)
	for item in items:
		o.add_item(str(item))
	return o


func toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_panel.reset_size()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event
	if key.pressed and not key.echo and key.keycode == KEY_F1:
		toggle_panel()


func _process(_delta: float) -> void:
	# Keep the level box in step with Next, Replay and the like.
	_spin.max_value = Level.level_count()
	_spin.set_value_no_signal(level.level_index + 1)


func _say(text: String) -> void:
	_status.text = text


# --- Playing ---------------------------------------------------------------

func _go(index: int) -> void:
	_run_id += 1
	_stop_record()
	if editor.active:
		editor.exit()
		_set_edit_rows(false)
	if level.load_level(clampi(index, 0, Level.level_count() - 1)):
		_say("Level %d: %s" % [level.level_index + 1, Level.level_paths()[level.level_index].get_file()])
	else:
		_say("That level has errors (see the output).")


## Replays the level's stored solution with the same drags a player would make.
func _solve() -> void:
	var d: LevelData = level.data
	if d == null or d.solution.is_empty():
		_say("This level has no stored solution. Press Rec and play it to record one.")
		return
	if editor.active:
		editor.set_testing(true)
	_run_id += 1
	var id: int = _run_id
	level.reset_level()
	for step in d.solution:
		var rope: Rope = level.world.ropes[step["rope"]]
		var pin: Pin = rope.pin_start if step["end"] == 0 else rope.pin_end
		level.world.grab(pin)
		for target: Vector2 in step["path"]:
			var from: Vector2 = pin.drag_target
			var frames: int = clampi(int(from.distance_to(target) / 10.0), 4, 30)
			for k in frames:
				if id != _run_id:
					return
				pin.on_drag(from.lerp(target, float(k + 1) / float(frames)))
				await get_tree().physics_frame
		level._drop_held()
		for _k in 30:
			await get_tree().physics_frame
		if id != _run_id:
			return
	_say("Solution replayed. Solved: %s" % str(level.is_solved()))


## Records the drags you make as the level's solution (written to the file by Save).
func _toggle_record() -> void:
	if _rec:
		_stop_record()
		if level.data != null:
			level.data.solution = _rec_steps.duplicate()
		_say("Recorded %d drags. Press Save to keep them." % _rec_steps.size())
		return
	if level.data == null:
		return
	_run_id += 1
	if editor.active:
		editor.set_testing(true)
	level.reset_level()
	_rec = true
	_rec_steps = []
	_rec_pin = null
	_rec_button.text = "Stop rec"
	_say("Recording: solve the level, then press Stop rec.")


func _stop_record() -> void:
	_rec = false
	_rec_pin = null
	_rec_button.text = "Rec"


func _physics_process(_delta: float) -> void:
	if not _rec:
		return
	var held: Pin = level.world.held_pin
	if held != null:
		if _rec_pin == null:
			_rec_pin = held
			_rec_path = PackedVector2Array()
		if _rec_path.is_empty() or held.drag_target.distance_to(_rec_path[-1]) >= REC_SPACING:
			_rec_path.append(held.drag_target)
	elif _rec_pin != null:
		if _rec_path.is_empty() or _rec_pin.position.distance_to(_rec_path[-1]) > 4.0:
			_rec_path.append(_rec_pin.position)
		var rope: Rope = _rec_pin.rope
		_rec_steps.append({"rope": level.world.ropes.find(rope), "end": 0 if rope.pin_start == _rec_pin else 1, "path": _rec_path})
		_rec_pin = null


# --- Editing ---------------------------------------------------------------

func _toggle_edit() -> void:
	if editor.active:
		editor.exit()
		level.reset_level()
	else:
		_stop_record()
		_run_id += 1
		editor.enter()
	_set_edit_rows(editor.active)


func _set_edit_rows(on: bool) -> void:
	for r in _edit_rows:
		r.visible = on
	_refresh()


## Shows what is selected and what is wrong with the level.
func _refresh() -> void:
	if not editor.active:
		return
	var sel: int = editor.selected_rope
	if sel >= 0 and sel < level.data.ropes.size():
		var rope: Dictionary = level.data.ropes[sel]
		for end in 2:
			_pin_options[end].select(LevelData.PIN_TYPES.find(rope["pins"][end]))
		_type_option.select(["normal", "elastic", "ghost"].find(rope["type"]))
	var errors: PackedStringArray = editor.problems()
	_say("Editing%s. Rope %d selected. %s" % [" (testing)" if editor.testing else "", sel,
		"Problems: " + "; ".join(errors) if not errors.is_empty() else "No problems."])


func _new_level() -> void:
	var d: LevelData = LevelData.new()
	d.id = "level_new"
	d.generator = "hand"
	d.hand_edited = true
	d.star_times = [60.0, 120.0]
	_run_id += 1
	level.apply_level_data(d)
	if editor.active:
		editor.exit()
	editor.enter()
	_set_edit_rows(true)


func _save() -> void:
	var paths: PackedStringArray = Level.level_paths()
	if level.level_index < paths.size() and level.data != null and level.data.id != "level_new":
		_write(paths[level.level_index])
	else:
		_say("Type a file name and press Save as.")


func _save_as() -> void:
	var file_name: String = _name_edit.text.strip_edges().get_basename()
	if file_name.is_empty() or not file_name.is_valid_filename():
		_say("Type a file name such as level_000_name.")
		return
	if not file_name.begins_with("level_"):
		file_name = "level_" + file_name
	_write(Level.LEVELS_DIR + file_name + ".json")


func _write(path: String) -> void:
	var d: LevelData = level.data
	var errors: PackedStringArray = editor.problems() if editor.active else d.errors
	if not errors.is_empty():
		_say("Not saved. Problems: " + "; ".join(errors))
		return
	d.hand_edited = true  # the level generator must never overwrite it
	if d.generator.is_empty():
		d.generator = "hand"
	d.id = path.get_file().get_basename()
	var err: Error = d.save(path)
	if err != OK:
		_say("Could not write %s (error %d)." % [path, err])
		return
	level.level_index = maxi(Level.level_paths().find(path), 0)
	_say("Saved %s (level %d). Solution: %d drags." % [path.get_file(), level.level_index + 1, d.solution.size()])
