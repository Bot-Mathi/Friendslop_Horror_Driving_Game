extends "res://Scripts/Car/Vehicle.gd"

# Only what is special for the car: The doors, the steering wheel, the handbrake lever and the four wheels.
# Everything it has in common with the Vespa is in Vehicle.gd

@export_group("Steering")
@export var max_wheel_turn : float = 100.0 # How many degrees the steering wheel turns to each side

@export_group("Doors")
@export var door_angle : float = 65.0 # How far the doors open
@export var door_speed : float = 200.0 # Degrees per second

@onready var HANDBRAKE_LEVER = $Handbrake/Car_Handbrake/Lever
@onready var STEERING_WHEEL = $Car_Model/Mount_SteeringWheel/SteeringWheel
@onready var CABIN_LIGHT = $Cabin_Light # In the ceiling
@onready var DOOR_LEFT = $Car_Model/Mount_Door_L/Door_L
@onready var DOOR_RIGHT = $Car_Model/Mount_Door_R/Door_R

func _ready():
	super() # Runs the same function in Vehicle.gd first
	switches["Cabin light"] = false

func _physics_process(delta: float) -> void:
	super(delta) # Runs the same function in Vehicle.gd first
	turn_steering_wheel(delta)
	move_handbrake_lever(delta)
	CABIN_LIGHT.visible = is_on("Cabin light") and not ELECTRICITY.is_dark
	move_door(DOOR_LEFT, -door_angle, delta)
	move_door(DOOR_RIGHT, door_angle, delta)

# The light in the cabin counts just as much as the headlights
func has_light_on() -> bool:
	return super() or is_on("Cabin light")

# Runs in Vehicle.gd first, and turns on the engine and the headlights
func set_driver(id : int):
	super(id)
	if id != 0:
		switches["Cabin light"] = true

# The seat you get when you open a door. It is null if someone already sits there
func get_free_seat(door : StaticBody3D) -> StaticBody3D:
	var person = driver if door.is_in_group("Driver") else passenger
	return door if person == 0 else null

# The lever points up when the handbrake is on
func move_handbrake_lever(delta : float):
	var angle = 50.0 if handbrake_on else 10.0
	HANDBRAKE_LEVER.rotation_degrees.x = move_toward(HANDBRAKE_LEVER.rotation_degrees.x, angle, 250.0 * delta)

# Only the model turns, because the seat is also inside the door node
func move_door(door : Node3D, open_angle : float, delta : float):
	var model = door.get_child(0)
	var angle = open_angle if door in open_doors else 0.0
	model.rotation_degrees.y = move_toward(model.rotation_degrees.y, angle, door_speed * delta)

# The steering wheel in front of the driver. The driver's hands follow it
func turn_steering_wheel(delta : float):
	wheel_turn = lerp(wheel_turn, steering, 12 * delta)
	STEERING_WHEEL.rotation_degrees.z = wheel_turn * max_wheel_turn

func stabilize():
	super()

	var wheels_on_ground = 0
	for wheel in WHEELS:
		if wheel.is_colliding():
			wheels_on_ground += 1

	if wheels_on_ground < 3:
		# Turn the car upright when it is in the air
		apply_torque(global_basis.y.cross(Vector3.UP) * inertia - angular_velocity * 1000.0)
	else:
		stop_spin()
