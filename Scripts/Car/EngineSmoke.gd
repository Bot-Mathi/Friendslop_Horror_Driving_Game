extends GPUParticles3D

# Smoke from the engine when the hood is gone. It blocks the view for the driver

@onready var CAR = get_parent()

func _process(_delta: float) -> void:
	emitting = CAR.is_on("Engine") and not CAR.PARTS.has_part("Hood")
