class_name Progress
extends RefCounted
## The player's saved progress and settings, in user://progress.cfg (a ConfigFile).
## Levels unlock in order: level 1 is always open, and winning a level opens the next.
## Nothing here ever limits play (player-promises): a won level can be replayed any time.

const DEFAULT_PATH: String = "user://progress.cfg"

var path: String = DEFAULT_PATH
## Best stars (1-3) per won level index; missing = never won.
var stars: Dictionary = {}
## Best finish time (seconds) per won level index.
var best_times: Dictionary = {}
var music_on: bool = true
var sound_on: bool = true
var haptics_on: bool = true
## Debug builds only (roadmap 4.5): every level open, to jump to any level. Ignored in
## release builds.
var debug_all_open: bool = false
## Cosmetics unlocked by a rewarded ad (others unlock by level, see Cosmetics).
var owned_cosmetics: PackedStringArray = PackedStringArray()
## Equipped cosmetic id per kind (board, rope, pin, win); missing = default.
var equipped: Dictionary = {}


static func load_from(file_path: String = DEFAULT_PATH) -> Progress:
	var p: Progress = Progress.new()
	p.path = file_path
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(file_path) != OK:
		return p
	for key in cfg.get_section_keys("stars") if cfg.has_section("stars") else PackedStringArray():
		p.stars[int(key)] = clampi(int(cfg.get_value("stars", key, 0)), 1, 3)
	for key in cfg.get_section_keys("times") if cfg.has_section("times") else PackedStringArray():
		p.best_times[int(key)] = float(cfg.get_value("times", key, 0.0))
	p.music_on = bool(cfg.get_value("settings", "music", true))
	p.sound_on = bool(cfg.get_value("settings", "sound", true))
	p.haptics_on = bool(cfg.get_value("settings", "haptics", true))
	p.debug_all_open = bool(cfg.get_value("debug", "all_open", false))
	var owned: Variant = cfg.get_value("cosmetics", "owned", PackedStringArray())
	if owned is PackedStringArray or owned is Array:  # a hand-edited or corrupt value must not crash startup
		p.owned_cosmetics = PackedStringArray(owned)
	for kind in Cosmetics.KINDS:
		if cfg.has_section_key("equipped", kind):
			p.equipped[kind] = str(cfg.get_value("equipped", kind))
	return p


func save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	for i in stars:
		cfg.set_value("stars", str(i), stars[i])
	for i in best_times:
		cfg.set_value("times", str(i), best_times[i])
	cfg.set_value("settings", "music", music_on)
	cfg.set_value("settings", "sound", sound_on)
	cfg.set_value("settings", "haptics", haptics_on)
	cfg.set_value("cosmetics", "owned", owned_cosmetics)
	for kind in equipped:
		cfg.set_value("equipped", kind, equipped[kind])
	if debug_all_open:
		cfg.set_value("debug", "all_open", true)
	var err: Error = cfg.save(path)
	if err != OK:
		push_warning("couldn't save progress to %s (error %d)" % [path, err])


## Records a win; keeps the best stars and time. Returns true if the level was new.
func record_win(index: int, seconds: float, earned: int) -> bool:
	var first: bool = not stars.has(index)
	stars[index] = maxi(int(stars.get(index, 0)), clampi(earned, 1, 3))
	best_times[index] = minf(float(best_times.get(index, INF)), seconds)
	return first


func is_won(index: int) -> bool:
	return stars.has(index)


func stars_for(index: int) -> int:
	return int(stars.get(index, 0))


func is_unlocked(index: int) -> bool:
	if debug_all_open and OS.is_debug_build():
		return true
	return index == 0 or is_won(index - 1)


## The first level not yet won (where Play continues), capped to the last level.
func next_unplayed(level_count: int) -> int:
	for i in level_count:
		if not is_won(i):
			return i
	return maxi(level_count - 1, 0)


func total_stars() -> int:
	var total: int = 0
	for i in stars:
		total += int(stars[i])
	return total
