extends SceneTree
## UI layout check (roadmap 5.7): home, play, win, pause, settings and looks screens at
## several window shapes, saved as PNGs. Needs a window:
## godot --path new-game-project --resolution 405x877 -s res://tools/ui_screenshots.gd -- outdir
## (one window size per run, because the screens lay out once at start-up).
## Uses a throwaway progress file.

const PROGRESS: String = "user://ui_shots_progress.cfg"
const SCREENS: Array[String] = ["home", "play", "win", "pause", "settings", "looks"]

var game: Game
var out: String = "user://ui_shots/"
var step: int = 0
var screen_i: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.progress_path = PROGRESS
	root.add_child(game)


func _show(name: String) -> void:
	game.settings.visible = false
	game.looks.visible = false
	game.level.set_paused(false)
	match name:
		"home":
			game.show_home()
		"play":
			game.progress.debug_all_open = true
			game.play(18)
		"win":
			game.play(0)
			game.level.won = true
			game.level.elapsed = 42.0
			game.level._update_hud()
		"pause":
			game.play(0)
			game.level.set_paused(true)
		"settings":
			game.show_home()
			game.settings.open(game.progress)
		"looks":
			game.show_home()
			game.looks.open(game.progress)


func _process(_delta: float) -> bool:
	step += 1
	if step == 1:
		for i in 11:
			game.progress.record_win(i, 50.0 + 10.0 * i, 3 - i % 3)
	if step % 8 == 1:
		_show(SCREENS[screen_i])
	elif step % 8 == 0:
		var s: Vector2i = DisplayServer.window_get_size()
		var img: Image = root.get_texture().get_image()
		var path: String = ProjectSettings.globalize_path(out).path_join("%dx%d_%s.png" % [s.x, s.y, SCREENS[screen_i]])
		img.save_png(path)
		print("saved ", path, " viewport ", root.get_visible_rect().size, " window ", DisplayServer.window_get_size())
		screen_i += 1
		if screen_i >= SCREENS.size():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
			quit()
	return false
