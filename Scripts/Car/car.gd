extends RigidBody3D

const RADIANS_TO_RPM = 60.0 / TAU

@export_group("Engine")
@export var max_torque : float = 820.0
@export var max_rpm : float = 7000.0
@export var idle_rpm : float = 700.0
@export var engine_drag : float = 0.009 # Slows the car down when you let go of the throttle
@export var torque_curve : Curve # How much of max_torque we get, from 0 rpm to max_rpm

@export_group("Gears")
@export var gear_ratios : Array[float] = [3.01, 2.07, 1.43, 1.0, 0.84, 0.5]
@export var reverse_ratio : float = 3.28
@export var final_drive : float = 3.45 # Every gear is multiplied by this
@export var shift_time : float = 0.15
@export var shift_up_rpm : float = 6300.0
@export var shift_down_rpm : float = 4900.0

@export_group("Grip")
@export var back_grip : float = 1.35 # More than 1 climbs hills better, and slides less in turns
@export var wheelspin_grip : float = 0.3 # Grip left in the back wheels with throttle and handbrake together

@export_group("Brakes")
@export var front_brake_torque : float = 1750.0
@export var rear_brake_torque : float = 500.0 # Lower than the front, so the back does not slide out when braking
@export var handbrake_torque : float = 2000.0 # Enough to lock the back wheels
@export var handbrake_front_torque : float = 1200.0 # Makes the handbrake stop quicker. Higher drifts less

@export_group("Steering")
@export var max_steering_angle : float = 40.0
@export var steering_speed : float = 90.0 # The faster the car drives, the slower it steers
@export var countersteer_assist : float = 1.0 # Turns the wheels towards where the car is sliding
@export var max_wheel_turn : float = 100.0 # How many degrees the steering wheel turns to each side

@export_group("Doors")
@export var door_angle : float = 65.0 # How far the doors open
@export var door_speed : float = 200.0 # Degrees per second

@export_group("Sound")
@export var volume : float = 0.3 # Twice as loud with full throttle

@export_group("Stability")
@export var air_drag : float = 0.47
@export var anti_spin : float = 60000.0

var driving : bool = false # The player sets this when getting in and out
var handbrake_locked : bool = true # E on the lever. It stays on or off when you leave the car
var handbrake_held : bool = false # Space while driving. It lets go when you do
var handbrake_on : bool = true # True when the handbrake is locked or held
var engine_power : float = 1.0 # CarDamage lowers this when the car crashes

var open_door : Node3D # The door someone is climbing through. The player sets this

var throttle : float = 0.0
var brake : float = 0.0
var steering_input : float = 0.0

var speed : float = 0.0 # Meters per second. Negative when driving backwards
var steering : float = 0.0
var rpm : float = 0.0
var gear : int = 1 # -1 is reverse
var _shift_timer : float = 0.0
var _still_time : float = 0.0 # Seconds the car has been standing still with the handbrake on

@onready var FRONT_LEFT = $Front_Left
@onready var FRONT_RIGHT = $Front_Right
@onready var BACK_LEFT = $Back_Left
@onready var BACK_RIGHT = $Back_Right
@onready var WHEELS = [FRONT_LEFT, FRONT_RIGHT, BACK_LEFT, BACK_RIGHT]
@onready var ENGINE_SOUND = $EngineSound
@onready var HANDBRAKE_LEVER = $Handbrake/Car_Handbrake/Lever
@onready var STEERING_WHEEL = $Car_Model/Mount_SteeringWheel/SteeringWheel
@onready var DOOR_LEFT = $Car_Model/Mount_Door_L/Door_L
@onready var DOOR_RIGHT = $Car_Model/Mount_Door_R/Door_R

func _physics_process(delta: float) -> void:
	speed = linear_velocity.dot(-global_basis.z)

	get_input()
	steer(delta)
	turn_steering_wheel(delta)
	move_handbrake_lever(delta)
	move_door(DOOR_LEFT, -door_angle, delta)
	move_door(DOOR_RIGHT, door_angle, delta)
	park(delta)
	if sleeping:
		return

	change_gear(delta)
	drive(delta)
	stabilize()
	engine_sound()

func get_input():
	throttle = 0.0
	brake = 0.0
	steering_input = 0.0

	if driving:
		throttle = Input.get_action_strength("Throttle")
		brake = Input.get_action_strength("Brakes")
		steering_input = Input.get_axis("Steer Right", "Steer Left")
		# Only works while the car is moving. To park, you have to pull the lever with E
		if Input.is_action_just_pressed("Handbrake") and linear_velocity.length() > 1.0:
			handbrake_held = true

	if not driving or not Input.is_action_pressed("Handbrake"):
		handbrake_held = false
	handbrake_on = handbrake_locked or handbrake_held

	# In reverse, the brake pedal drives and the throttle pedal brakes
	if gear == -1:
		var old_throttle = throttle
		throttle = brake
		brake = old_throttle

func steer(delta : float):
	var steering_change = steering_speed / max(abs(speed), 1.0) * delta
	steering = move_toward(steering, steering_input, steering_change)

	# Find the angle between where the car points, and where it is moving
	var slide_angle = 0.0
	if speed > 3.0:
		slide_angle = atan2(-linear_velocity.dot(global_basis.x), speed)

	# Turn the wheels less at high speed, so the front tires keep their grip
	var angle = steering * deg_to_rad(max_steering_angle) / (1.0 + abs(speed) * 0.08)
	angle += slide_angle * countersteer_assist
	FRONT_LEFT.rotation.y = angle
	FRONT_RIGHT.rotation.y = angle

# The lever points up when the handbrake is on
func move_handbrake_lever(delta : float):
	var angle = 50.0 if handbrake_on else 10.0
	HANDBRAKE_LEVER.rotation_degrees.x = move_toward(HANDBRAKE_LEVER.rotation_degrees.x, angle, 250.0 * delta)

# Only the model turns, because the seat is also inside the door node
func move_door(door : Node3D, open_angle : float, delta : float):
	var model = door.get_child(0)
	var angle = open_angle if door == open_door else 0.0
	model.rotation_degrees.y = move_toward(model.rotation_degrees.y, angle, door_speed * delta)

# The steering wheel in front of the driver. The driver's hands follow it
func turn_steering_wheel(delta : float):
	STEERING_WHEEL.rotation_degrees.z = lerp(STEERING_WHEEL.rotation_degrees.z, steering * max_wheel_turn, 12 * delta)

# A parked car goes to sleep, so it doesn't slowly slide down the hill.
# It wakes up when something hits it, or when you try to drive
func park(delta : float):
	if handbrake_on and throttle == 0 and linear_velocity.length() < 0.1:
		_still_time += delta
	else:
		_still_time = 0.0
	sleeping = _still_time > 1.0

func change_gear(delta : float):
	# Wait until the last gear change is done
	_shift_timer -= delta
	if _shift_timer > 0:
		return

	var old_gear = gear
	if gear == -1:
		if brake > 0 and speed > -1.0:
			gear = 1
	elif gear == 1 and brake > 0 and speed < 1.0:
		gear = -1
	elif gear < gear_ratios.size() and get_rpm_in_gear(gear) > shift_up_rpm:
		gear += 1
	elif gear > 1 and get_rpm_in_gear(gear - 1) < shift_down_rpm:
		gear -= 1

	if gear != old_gear:
		_shift_timer = shift_time

func get_gear_ratio(of_gear : int) -> float:
	if of_gear == -1:
		return -reverse_ratio * final_drive
	return gear_ratios[of_gear - 1] * final_drive

# The rpm the engine would have in a gear, at the speed the car is driving
func get_rpm_in_gear(of_gear : int) -> float:
	return speed / BACK_LEFT.radius * get_gear_ratio(of_gear) * RADIANS_TO_RPM

func drive(delta : float):
	# The back wheels are connected, so they always spin at the same speed
	var spin = (BACK_LEFT.spin + BACK_RIGHT.spin) / 2
	BACK_LEFT.spin = spin
	BACK_RIGHT.spin = spin

	# The engine is connected to the back wheels through the gears
	rpm = max(spin * get_gear_ratio(gear) * RADIANS_TO_RPM, idle_rpm)

	var torque = 0.0
	# No power while changing gear, or when the engine spins too fast
	if _shift_timer <= 0 and rpm < max_rpm:
		torque = torque_curve.sample(rpm / max_rpm) * max_torque * throttle * engine_power
	if rpm > idle_rpm:
		torque -= rpm * engine_drag

	var wheel_torque = torque * get_gear_ratio(gear) / 2
	var front_brake = brake * front_brake_torque
	var rear_brake = brake * rear_brake_torque

	# The handbrake locks the back wheels. With throttle, it makes them spin instead
	var grip = back_grip
	if handbrake_on:
		if throttle > 0:
			grip = wheelspin_grip
		else:
			rear_brake += handbrake_torque
			front_brake = max(front_brake, handbrake_front_torque)
		# Hold the car when it is almost still, so you can't drive away with the handbrake on
		if linear_velocity.length() < 3.0:
			front_brake = front_brake_torque
	BACK_LEFT.grip_multiplier = grip
	BACK_RIGHT.grip_multiplier = grip

	# The car only drifts when the handbrake is on
	for wheel in WHEELS:
		wheel.drifting = handbrake_on

	FRONT_LEFT.update_wheel(0.0, front_brake, delta)
	FRONT_RIGHT.update_wheel(0.0, front_brake, delta)
	BACK_LEFT.update_wheel(wheel_torque, rear_brake, delta)
	BACK_RIGHT.update_wheel(wheel_torque, rear_brake, delta)

func stabilize():
	# Air resistance
	apply_central_force(-linear_velocity * linear_velocity.length() * air_drag)

	var wheels_on_ground = 0
	for wheel in WHEELS:
		if wheel.is_colliding():
			wheels_on_ground += 1

	if wheels_on_ground < 3:
		# Turn the car upright when it is in the air
		apply_torque(global_basis.y.cross(Vector3.UP) * inertia - angular_velocity * 1000.0)
	elif speed > 1.0:
		# Stop the car from spinning around when it slides sideways
		var slide = 1.0 - speed / linear_velocity.length() # 0 is straight ahead, 1 is sideways
		apply_torque(-global_basis.y * angular_velocity.y * slide * anti_spin)

func engine_sound():
	ENGINE_SOUND.pitch_scale = rpm / 8000.0
	ENGINE_SOUND.volume_db = linear_to_db(volume + throttle * volume)

# Fences are also bushes, they just look different
func _on_bush_detector_area_entered(bush : Area3D):
	bush.hit_by_car(self)
