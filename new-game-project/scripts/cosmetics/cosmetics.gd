class_name Cosmetics
extends RefCounted
## The cosmetics catalogue (design.md "Cosmetics", roadmap 6.1): board themes, rope styles,
## pin skins and win effects. Purely visual - nothing here changes how a level plays.
## Unlock: "free", "level:N" (win level N - free milestone rewards) or "ad" (watch one
## rewarded ad; the only thing ads ever give, player-promises).

const KINDS: Array[String] = ["board", "rope", "pin", "win"]
const KIND_NAMES: Dictionary = {"board": "Board", "rope": "Ropes", "pin": "Pins", "win": "Win effect"}
const ITEMS: Array[Dictionary] = [
	{"id": "board_clean", "kind": "board", "name": "Clean", "unlock": "free"},
	{"id": "board_paper", "kind": "board", "name": "Paper", "unlock": "level:15"},
	{"id": "board_pastel", "kind": "board", "name": "Pastel", "unlock": "level:30"},
	{"id": "board_neon", "kind": "board", "name": "Neon", "unlock": "ad"},
	{"id": "rope_classic", "kind": "rope", "name": "Classic", "unlock": "free"},
	{"id": "rope_soft", "kind": "rope", "name": "Soft", "unlock": "level:45"},
	{"id": "rope_glow", "kind": "rope", "name": "Glow", "unlock": "ad"},
	{"id": "pin_classic", "kind": "pin", "name": "Classic", "unlock": "free"},
	{"id": "pin_ring", "kind": "pin", "name": "Ring", "unlock": "level:60"},
	{"id": "pin_gem", "kind": "pin", "name": "Gem", "unlock": "ad"},
	{"id": "win_confetti", "kind": "win", "name": "Confetti", "unlock": "free"},
	{"id": "win_stars", "kind": "win", "name": "Star burst", "unlock": "ad"},
	{"id": "win_none", "kind": "win", "name": "None", "unlock": "free"},
]
const DEFAULTS: Dictionary = {"board": "board_clean", "rope": "rope_classic", "pin": "pin_classic", "win": "win_confetti"}


static func item(id: String) -> Dictionary:
	for it in ITEMS:
		if it["id"] == id:
			return it
	return {}


static func of_kind(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in ITEMS:
		if it["kind"] == kind:
			out.append(it)
	return out


## True if the player has item `id` (free, its milestone level won, or unlocked by an ad).
static func is_owned(id: String, progress: Progress) -> bool:
	var it: Dictionary = item(id)
	if it.is_empty():
		return false
	var unlock: String = it["unlock"]
	if unlock == "free":
		return true
	if unlock.begins_with("level:"):
		return progress.is_won(int(unlock.trim_prefix("level:")) - 1)
	return progress.owned_cosmetics.has(id)


## What the player must do to get `id`, for the Looks screen ("" if owned).
static func unlock_hint(id: String, progress: Progress) -> String:
	if is_owned(id, progress):
		return ""
	var unlock: String = item(id)["unlock"]
	if unlock.begins_with("level:"):
		return "Win level %s" % unlock.trim_prefix("level:")
	return "Watch an ad"


## The equipped item of `kind` (falls back to the default if it isn't owned any more).
static func equipped(kind: String, progress: Progress) -> String:
	var id: String = progress.equipped.get(kind, DEFAULTS[kind])
	return id if is_owned(id, progress) else DEFAULTS[kind]
