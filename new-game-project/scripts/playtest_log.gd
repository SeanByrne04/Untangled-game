class_name PlaytestLog
extends RefCounted
## Debug builds only (design.md "Platform & tech", level-generator skill): one CSV line per
## level attempt - won, reset or left - to user://playtest_log.csv, for tuning difficulty.
## Nothing is sent anywhere. Release builds write nothing.

const PATH: String = "user://playtest_log.csv"
const HEADER: String = "time,level,outcome,seconds,moves,resets"

## Tests point this elsewhere (or empty it to switch logging off).
static var path: String = PATH


static func write(level_number: int, outcome: String, seconds: float, moves: int, resets: int) -> void:
	if not OS.is_debug_build() or path == "":
		return
	var exists: bool = FileAccess.file_exists(path)
	var f: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if f == null:
		return
	if exists:
		f.seek_end()
	else:
		f.store_line(HEADER)
	f.store_line("%s,%d,%s,%.1f,%d,%d" % [Time.get_datetime_string_from_system(), level_number, outcome, seconds, moves, resets])
