extends RayCast3D

# How the car feels on each type of ground.
# Put the StaticBody3D of the ground in a group with the same name.
# Ground without a group feels like dirt.
# grip: How hard the tire can push before it slips
# forward_grip: Less than 1, so the wheels can spin and lock up
# stiffness: How fast the tire reacts when it starts to slip
# rolling_resistance: A tiny brake that is always on
const GROUNDS = {
	"Road": {"grip": 2.0, "forward_grip": 0.55, "stiffness": 820000.0, "rolling_resistance": 7.5},
	"Dirt": {"grip": 1.4, "forward_grip": 0.56, "stiffness": 100000.0, "rolling_resistance": 15.0},
	"Grass": {"grip": 1.0, "forward_grip": 0.8, "stiffness": 100000.0, "rolling_resistance": 30.0},
}

const SCRAPE_BRAKE = 2.5 # How hard a corner without a wheel brakes
const SCRAPE_WEIGHT = 2.0 # How hard it hangs down

@export var wheel_model : Node3D
@export var opposite_wheel : RayCast3D # The wheel on the other side of the car
@export var radius : float = 0.355

@export_group("Suspension")
@export var spring_length : float = 0.28
@export var spring_strength : float = 25000.0
@export var spring_damping : float = 4500.0 # Stops the car from bouncing
@export var anti_roll : float = 14700.0 # Stops the car from leaning in turns

@export_group("Tire")
@export var spin_weight : float = 5.0 # How hard it is to change the speed of the wheel

var spin : float = 0.0 # Radians per second. Positive is forwards
var compression : float = 0.0 # How many meters the spring is pressed together
var is_slipping : bool = false
var grip_multiplier : float = 1.0 # The car lowers this to make the wheel spin
var drifting : bool = false # The car sets this when the handbrake is on
var ground = GROUNDS["Dirt"] # The ground the wheel is on right now

@onready var CAR : RigidBody3D = get_parent()

func _ready():
	target_position = Vector3.DOWN * (spring_length + radius)
	set_collision_mask_value(6, true) # The roots of the trees

func _process(delta: float) -> void:
	wheel_model.position.y = min(compression - spring_length, 0.0)
	wheel_model.rotate_x(-spin * delta)

# The wheel fell off in a crash
func is_missing() -> bool:
	return wheel_model in CAR.PARTS.missing

func update_wheel(engine_torque : float, brake_torque : float, delta : float):
	spin += engine_torque / spin_weight * delta
	spin = move_toward(spin, 0.0, (brake_torque + ground.rolling_resistance) / spin_weight * delta)

	if is_missing():
		scrape()

	force_raycast_update()
	if is_missing() or not is_colliding():
		compression = 0.0
		is_slipping = false
		return

	ground = get_ground()
	var ground_point = get_collision_point()
	var weight = get_spring_force(ground_point, delta)
	var tire_force = get_tire_force(ground_point, weight, delta)

	# The ground pushes back on the wheel
	spin -= tire_force.y * radius / spin_weight * delta

	var force = get_collision_normal() * weight
	force += global_basis.x * tire_force.x
	force -= global_basis.z * tire_force.y
	CAR.apply_force(force, ground_point - CAR.global_position)

# Without the wheel, this corner of the car hangs down and scrapes along the ground, so the car pulls to that side
func scrape():
	var force = -CAR.linear_velocity.limit_length(1.0) * SCRAPE_BRAKE + Vector3.DOWN * SCRAPE_WEIGHT
	CAR.apply_force(force * CAR.mass, global_position - CAR.global_position)

func get_ground() -> Dictionary:
	for type in GROUNDS:
		if get_collider().is_in_group(type):
			return GROUNDS[type]
	return GROUNDS["Dirt"]

func get_spring_force(ground_point : Vector3, delta : float) -> float:
	var old_compression = compression
	compression = spring_length + radius - global_position.distance_to(ground_point)

	var force = compression * spring_strength
	force += (compression - old_compression) / delta * spring_damping
	force += (compression - opposite_wheel.compression) * anti_roll
	return max(force, 0.0) # The spring can only push, not pull

# x is the force sideways, and y is the force forwards
func get_tire_force(ground_point : Vector3, weight : float, delta : float) -> Vector2:
	var offset = ground_point - CAR.to_global(CAR.center_of_mass)
	var velocity = CAR.linear_velocity + CAR.angular_velocity.cross(offset)
	var side_speed = velocity.dot(global_basis.x)
	var forward_speed = velocity.dot(-global_basis.z)

	var slip_speed = spin * radius - forward_speed # How much faster the wheel spins than the ground moves

	# The tire pushes against the direction it slips
	var slip = Vector2(-side_speed, slip_speed) / (abs(forward_speed) + 1.0)
	var force = slip * ground.stiffness

	# Sideways and forwards share the same grip
	var max_force = weight * ground.grip * grip_multiplier
	is_slipping = force.length() > max_force
	if drifting:
		# When the wheels spin or lock up, there is almost no grip left sideways
		force = force.limit_length(max_force)
	else:
		# Use the grip sideways first, so the car doesn't spin around in turns.
		# Forwards only gets the grip that is left
		force.x = clamp(force.x, -max_force, max_force)
		var grip_left = sqrt(max_force * max_force - force.x * force.x)
		force.y = clamp(force.y, -grip_left, grip_left)
	force.y *= ground.forward_grip

	# Never push more than it takes to stop the slip, or the car starts to shake
	var max_side_force = abs(side_speed) * CAR.mass / CAR.WHEELS.size() / delta
	var max_forward_force = abs(slip_speed) * spin_weight / (radius * radius * delta)
	# Hold the car still when it is parked with the brakes on
	if spin == 0.0 and abs(forward_speed) < 1.0:
		max_forward_force *= 10
	force.x = clamp(force.x, -max_side_force, max_side_force)
	force.y = clamp(force.y, -max_forward_force, max_forward_force)
	return force
