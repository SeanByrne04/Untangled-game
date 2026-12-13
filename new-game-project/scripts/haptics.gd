class_name Haptics
extends RefCounted
## Short vibrations (pin snaps into a slot, level win, a weight landing). Respects the
## player's haptics setting, which Game sets from Progress.

const SNAP_MS: int = 18
const WIN_MS: int = 45

static var enabled: bool = true


static func buzz(ms: int) -> void:
	if enabled:
		Input.vibrate_handheld(ms)
