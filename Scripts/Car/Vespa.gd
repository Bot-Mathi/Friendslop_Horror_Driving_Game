extends "res://Scripts/Car/Vehicle.gd"

# Only what is special for the Vespa: It keeps its balance on two wheels, leans into the turns,
# and falls over when it crashes. The first person on it drives, and the second is the passenger.
# Everything it has in common with the car is in Vehicle.gd

const FORK_AXIS = Vector3(0, 0.934, -0.358) # The fork leans 21 degrees back, and it turns around this line

@export_group("Balance")
@export var max_lean : float = 40.0 # Degrees
@export var balance : float = 150.0 # How hard it tries to stay upright
@export var balance_damping : float = 25.0 # Stops it from wobbling
@export var lean_speed : float = 10.0 # How fast it leans into a turn. Lower is calmer
@export var weight_height : float = 0.25 # Where its weight is, in meters above the ground. Low keeps it upright
@export var fallen_weight_height : float = 0.55 # In the middle of the hitbox, so it lies flat on its side

var has_fallen : bool = false # It lies on the ground until someone picks it up
var _lean : float = 0.0 # How much it leans into the turn. Positive is to the left

@onready var FORK = $Vespa_Model/Fork
@onready var SEATS = $Seats
@onready var DRIVER_SEAT = $Seats/Driver/StaticBody3D
@onready var PASSENGER_SEAT = $Seats/Passenger/StaticBody3D

func _physics_process(delta: float) -> void:
	# It has no lever, only the switch in the book. When nobody sits on it, it stops and stays where it is
	if driver == 0:
		handbrake_locked = network_velocity.length() < 4.0
	if open_doors.size() > 0: # Someone is getting on, so they pick it up first
		has_fallen = false
		_still_time = 0.0

	super(delta) # Runs the same function in Vehicle.gd first
	turn_fork(delta)

	# The seats stay upright when it has fallen, so you can walk up to it like normal.
	# The boxes you look at to get on lie down together with the model
	SEATS.global_rotation = Vector3(0, global_rotation.y, 0) if has_fallen else global_rotation
	DRIVER_SEAT.global_rotation = global_rotation
	PASSENGER_SEAT.global_rotation = global_rotation

# It doesn't matter where you look. You drive if nobody else does, and else you are the passenger
func get_free_seat(_seat : StaticBody3D) -> StaticBody3D:
	if driver == 0:
		return DRIVER_SEAT
	if passenger == 0:
		return PASSENGER_SEAT
	return null

# When the driver gets off, the passenger becomes the driver
func set_driver(id : int):
	if id == 0 and not has_fallen:
		id = passenger
		passenger = 0
	if driver == 0:
		handbrake_locked = false # So you can drive right away
	super(id)

# The fork turns together with the front wheel, and the steering wheel sits on the fork
func turn_fork(delta : float):
	wheel_turn = lerp(wheel_turn, FRONT_WHEELS[0].rotation.y / deg_to_rad(max_steering_angle), 12 * delta)
	FORK.basis = Basis(FORK_AXIS, wheel_turn * deg_to_rad(max_steering_angle))

func drive(delta : float):
	if not has_fallen:
		super(delta)
		return

	# It lies on its side, so the wheels don't touch the ground
	rpm = idle_rpm
	for wheel in WHEELS:
		wheel.is_slipping = false

func stabilize():
	super()

	# The faster it goes through a turn, the more it leans, just like a real one
	var turn_force = speed * angular_velocity.y / 9.8
	var turn_lean = clamp(atan(turn_force), -deg_to_rad(max_lean), deg_to_rad(max_lean))
	_lean = lerp(_lean, turn_lean, lean_speed * get_physics_process_delta_time())

	center_of_mass.y = fallen_weight_height if has_fallen else weight_height
	if has_fallen:
		_lean = deg_to_rad(90)

	# Turn it towards the way it should lean
	var up = Vector3.UP.rotated(global_basis.z, _lean)
	var torque = global_basis.y.cross(up) * balance - angular_velocity * balance_damping
	if FRONT_WHEELS[0].is_colliding() or BACK_WHEELS[0].is_colliding():
		torque = torque.project(global_basis.z) # On the ground it only leans. The wheels do the rest
		stop_spin()
	if has_fallen:
		torque *= 0.15 # It tips over slowly
	apply_torque(torque * inertia.z)

# The Damage node calls this when it crashes hard, right before everyone is thrown off
func _on_damage_big_crash(crash_velocity : Vector3):
	has_fallen = true
	STORAGE.spill(crash_velocity) # The crate has no lid
