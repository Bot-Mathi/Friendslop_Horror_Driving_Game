extends RigidBody3D

# The sign is frozen until a car hits it. Then it flies away like everything else with physics

func _on_car_detector_body_entered(car : Node3D):
	if freeze:
		knock_over.call_deferred(car) # Physics can't change in the middle of a collision, so wait a moment

func knock_over(car : RigidBody3D):
	freeze = false
	add_collision_exception_with(car)
	linear_velocity = car.linear_velocity * 0.7 + Vector3.UP * 3
	angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	car.CRASH_SOUNDS.SIGN_HIT.play()
