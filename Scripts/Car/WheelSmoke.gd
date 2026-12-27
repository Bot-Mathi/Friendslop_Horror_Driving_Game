extends GPUParticles3D

@onready var CAR = get_parent()

func _process(_delta: float) -> void:
	# No smoke when the car stands still, also when the wheels spin with the handbrake on
	if CAR.linear_velocity.length() < 1.0:
		return

	for wheel in CAR.WHEELS:
		if wheel.is_slipping:
			var smoke_position = Transform3D(Basis(), wheel.get_collision_point())
			emit_particle(smoke_position, Vector3.ZERO, Color.WHITE, Color.WHITE, EMIT_FLAG_POSITION)
