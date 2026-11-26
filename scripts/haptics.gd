class_name Haptics
extends RefCounted
## Short vibrations on phones. Does nothing on desktop.

static var enabled := true


static func tap() -> void:
	_buzz(12, 0.35)


static func dog() -> void:
	_buzz(30, 0.7)


static func error() -> void:
	_buzz(150, 1.0)


static func win() -> void:
	_buzz(250, 0.8)


static func _buzz(ms: int, amplitude: float) -> void:
	if enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amplitude)
