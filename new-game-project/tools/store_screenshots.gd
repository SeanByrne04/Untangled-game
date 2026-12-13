extends SceneTree
## Store screenshots (roadmap 8.3): home screen, three levels at their start (one early,
## one with weight pins, one late) and the win card, saved to ../store/screenshots/.
## Needs a window: godot --path new-game-project -s res://tools/store_screenshots.gd
## Uses a throwaway progress file, so the real one is untouched.

const OUT: String = "../store/screenshots/"
const PROGRESS: String = "user://screenshots_progress.cfg"
## Levels to show (1-based); missing ones are skipped.
const LEVELS: Array[int] = [3, 18, 52]

var game: Game
var frame: int = 0
var shots: Array[Callable] = []
var _n: int = 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join(OUT))
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	game.progress_path = PROGRESS
	root.add_child(game)
	shots.append(func() -> String:
		for i in 11:
			game.progress.record_win(i, 50.0 + 10.0 * i, 3 - i % 3)
		game.show_home()
		return "home")
	for n in LEVELS:
		if n <= Level.level_count():
			shots.append(func() -> String:
				game.progress.debug_all_open = true
				game.play(n - 1)
				return "level_%03d" % n)
	shots.append(func() -> String:
		game.play(0)
		game.level.won = true
		game.level.elapsed = 42.0
		game.level._update_hud()
		return "win")


func _process(_delta: float) -> bool:
	frame += 1
	if frame % 6 == 1:
		if _n > 0:
			var path: String = ProjectSettings.globalize_path("res://").path_join(OUT).path_join("%d_%s.png" % [_n, _last])
			root.get_texture().get_image().save_png(path)
			print("saved ", path)
		if _n >= shots.size():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
			quit()
			return false
		_last = shots[_n].call()
		_n += 1
	return false


var _last: String = ""
