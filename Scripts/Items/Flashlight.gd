extends "res://Scripts/Car/Part.gd"

# It is only on while someone holds it, and turns off when it hangs on the belt

@onready var LIGHT = $Light

func _process(_delta: float) -> void:
	LIGHT.visible = carrier != null and carrier.carried == self
	if LIGHT.visible: # It shines where you look, also for your friends
		LIGHT.global_basis = Basis.from_euler(Vector3(carrier._relative_pitch, carrier._relative_yaw, 0))
