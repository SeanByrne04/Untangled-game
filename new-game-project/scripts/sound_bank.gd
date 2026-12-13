class_name SoundBank
extends Node
## Plays sound effects and the music loop (placeholder sounds in assets/audio, made by a
## script - to be replaced). Game creates one and hands it to Sfx; game code only calls
## Sfx.play("snap"), so it works (silently) without one, e.g. in tests.

const SOUNDS: Dictionary = {
	"grab": "res://assets/audio/grab.wav",
	"drop": "res://assets/audio/drop.wav",
	"snap": "res://assets/audio/snap.wav",
	"win": "res://assets/audio/win.wav",
}
const MUSIC: String = "res://assets/audio/music_loop.wav"
const PLAYERS: int = 4
const MUSIC_DB: float = -10.0
const MUSIC_DELAY: float = 0.6

var sound_on: bool = true
var music_on: bool = true:
	set(value):
		music_on = value
		_update_music()

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _music: AudioStreamPlayer
var _started: bool = false


func _ready() -> void:
	for key in SOUNDS:
		_streams[key] = load(SOUNDS[key])
	for _i in PLAYERS:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.stream = load(MUSIC)
	_music.volume_db = MUSIC_DB
	_music.finished.connect(_update_music)  # loop
	add_child(_music)
	# Music starts a moment after launch, not on the very first frame.
	get_tree().create_timer(MUSIC_DELAY).timeout.connect(func() -> void:
		_started = true
		_update_music())


func play(key: String) -> void:
	if not sound_on or not _streams.has(key):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[key]
	p.play()


func _update_music() -> void:
	if _music == null or not _started:
		return
	if music_on and not _music.playing:
		_music.play()
	elif not music_on:
		_music.stop()


func _exit_tree() -> void:
	if _music != null:
		_music.stop()
		_music.stream = null
