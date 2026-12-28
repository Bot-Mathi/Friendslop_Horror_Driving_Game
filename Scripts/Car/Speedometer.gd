extends Node3D

# Turns the needle, so it shows how fast the car or the Vespa is driving

const MAX_SPEED = 200.0 # The last number on the speedometer, in km/h
const MAX_ANGLE = 120.0 # The needle turns this many degrees to each side. It points straight up at half speed

@export var vehicle : RigidBody3D # The car or the Vespa that the speedometer sits in

@onready var NEEDLE = $Needle

func _process(delta: float) -> void:
	if vehicle == null: # The ones in New_Models.tscn don't sit in a real vehicle
		return

	# The vehicle's speed is in meters per second. Multiply by 3.6 to get km/h
	var speed = min(vehicle.linear_velocity.length() * 3.6, MAX_SPEED)
	var angle = lerp(MAX_ANGLE, -MAX_ANGLE, speed / MAX_SPEED)
	NEEDLE.rotation_degrees.z = lerp(NEEDLE.rotation_degrees.z, angle, 10 * delta)
