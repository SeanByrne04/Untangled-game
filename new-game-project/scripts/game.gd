class_name Game
extends Node
## The app shell: home screen (level path, Play, Settings) and the play screen (Level).
## Saves progress after every win and settings change. Game logic never depends on this.

const LEVEL_SCENE: String = "res://scenes/level.tscn"

var progress: Progress
var level: Level
var home: HomeScreen
var settings: SettingsPanel
var sound: SoundBank
var looks: LooksPanel
## Where progress is saved (tests point this elsewhere before adding the Game to the tree).
var progress_path: String = Progress.DEFAULT_PATH


func _ready() -> void:
	# Taller phones show more than the 720x1280 layout (stretch aspect keep_width): the
	# extra space is plain board colour.
	progress = Progress.load_from(progress_path)
	Look.apply(progress)
	RenderingServer.set_default_clear_color(Look.board)
	Haptics.enabled = progress.haptics_on
	sound = SoundBank.new()
	sound.sound_on = progress.sound_on
	sound.music_on = progress.music_on
	add_child(sound)
	Sfx.bank = sound
	get_tree().set_quit_on_go_back(false)
	level = (load(LEVEL_SCENE) as PackedScene).instantiate() as Level
	level.loop_levels = false
	add_child(level)
	level.level_won.connect(_on_level_won)
	level.home_requested.connect(show_home)
	level.win_dismissed.connect(_on_win_dismissed)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	home = HomeScreen.new()
	layer.add_child(home)
	home.level_chosen.connect(play)
	home.settings_pressed.connect(func() -> void: settings.open(progress))
	settings = SettingsPanel.new()
	layer.add_child(settings)
	settings.closed.connect(func() -> void: home.refresh(Level.level_count(), progress))
	settings.changed.connect(_apply_settings)
	home.looks_pressed.connect(func() -> void: looks.open(progress))
	looks = LooksPanel.new()
	looks.progress = progress
	layer.add_child(looks)
	looks.changed.connect(_on_looks_changed)
	looks.closed.connect(func() -> void: progress.save())
	looks.ad_requested.connect(func(id: String) -> void:
		var ads: Node = _ads()
		if ads != null:
			ads.show_rewarded_cosmetic(id))
	var ads: Node = _ads()
	if ads != null:
		ads.cosmetic_reward_granted.connect(_on_cosmetic_granted)
		ads.set_banner_visible(true)
	show_home()


func _apply_settings() -> void:
	Haptics.enabled = progress.haptics_on
	sound.sound_on = progress.sound_on
	sound.music_on = progress.music_on


func show_home() -> void:
	level.log_leave()
	level.set_paused(false)
	level.set_active(false)
	home.visible = true
	home.refresh(Level.level_count(), progress)


func play(index: int) -> void:
	if index >= Level.level_count() or not progress.is_unlocked(index):
		return
	home.visible = false
	settings.visible = false
	looks.visible = false
	level.set_active(true)
	level.load_level(index)


func is_home() -> bool:
	return home.visible


func _on_level_won(index: int, seconds: float, stars: int) -> void:
	progress.record_win(index, seconds, stars)
	progress.save()
	var ads: Node = _ads()
	if ads != null:
		ads.on_level_won(index + 1, LevelPath.MILESTONES.has(index + 1))


func _on_win_dismissed() -> void:
	var ads: Node = _ads()
	if ads != null:
		ads.show_due_interstitial()


func _on_cosmetic_granted(id: String) -> void:
	looks.grant(id)
	progress.save()


func _on_looks_changed() -> void:
	Look.apply(progress)
	RenderingServer.set_default_clear_color(Look.board)
	level.queue_redraw()
	for pin in level.world.pins:
		pin.queue_redraw()


## The AdManager autoload, if running (game code talks to ads only through it).
func _ads() -> Node:
	return get_node_or_null("/root/AdManager")


## Android back: closes Settings, opens/closes the pause menu, or (on the home screen) quits.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if settings.visible:
		settings.close()
	elif looks.visible:
		looks.close()
	elif is_home():
		get_tree().quit()
	elif level.won:
		show_home()
	else:
		level.set_paused(not level.paused)


func _exit_tree() -> void:
	if Sfx.bank == sound:
		Sfx.bank = null
	Look.reset()
