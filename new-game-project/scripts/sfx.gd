class_name Sfx
extends RefCounted
## Sound effects from game code: Sfx.play("snap"). Does nothing until Game sets `bank`.

static var bank: SoundBank


static func play(key: String) -> void:
	if bank != null and is_instance_valid(bank):
		bank.play(key)
