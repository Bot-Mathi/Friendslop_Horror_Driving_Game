extends Node

# Finds out when the car crashes. The faster the crash, the more parts fly off (CarParts.gd).
# Speeds are in meters per second. Multiply by 3.6 to get km/h.
# Only the computer that moves the car looks for crashes, and then it tells everyone

signal crash(crash_speed : float) # Every crash that hurts
signal big_crash(crash_velocity : Vector3) # Throws everyone out of the car

const CRASH_TIME = 0.05 # One crash is often many small hits, first the roots and then the tree. This is how long we add them together
const CRASH_START = 3.0 # Losing this much speed all at once is the start of a crash

@export var safe_speed : float = 6.9 # Crashes slower than this do nothing. 6.9 is 25 km/h
@export var throw_out_speed : float = 22.2 # Drive faster than this (80 km/h) when you crash, and you fly out of the car

var _last_velocity : Vector3
var _velocity_before : Vector3 # How the car moved just before it crashed
var _crash_timer : float = 0.0 # Above 0 while the car is crashing
var _other_car : RigidBody3D # The car it crashed into. It is null if it hit something else

@onready var CAR = get_parent()

func _ready():
	CAR.contact_monitor = true # So the car knows what it touches
	CAR.max_contacts_reported = 4

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or CAR.freeze:
		_last_velocity = CAR.network_velocity # So it is ready if you become the driver
		_crash_timer = 0.0
		return

	# Brakes and tires slow the car down a little at a time.
	# So when it loses a lot of speed all at once, it has hit something
	if _crash_timer > 0:
		_crash_timer -= delta
		if _crash_timer <= 0:
			finish_crash()
	elif get_lost_speed(_last_velocity) > CRASH_START:
		_velocity_before = _last_velocity
		_crash_timer = CRASH_TIME
		_other_car = get_other_car()

	_last_velocity = CAR.linear_velocity

func get_lost_speed(old_velocity : Vector3) -> float:
	var lost_velocity = old_velocity - CAR.linear_velocity
	lost_velocity.y = 0 # Landing after a jump is not a crash
	return lost_velocity.length()

func get_other_car() -> RigidBody3D:
	for body in CAR.get_colliding_bodies():
		if body.is_in_group("Car"):
			return body
	return null

func finish_crash():
	var crash_speed = get_lost_speed(_velocity_before)

	# A tree stands still, but another car rolls away, so you lose less speed. The parts still feel the whole hit,
	# and that is the speed both cars lost together. The heaviest car loses the least
	var hit_speed = crash_speed
	if _other_car != null:
		hit_speed += crash_speed * CAR.mass / _other_car.mass
	if hit_speed < safe_speed:
		return

	has_crashed.rpc(crash_speed)
	if not CAR.is_unbreakable:
		CAR.PARTS.crash(hit_speed, _velocity_before)

	# People fly the way they were driving. If something hit them while they stood still, they fly the way it pushed them
	var velocity = _velocity_before
	if CAR.linear_velocity.length() > velocity.length():
		velocity = CAR.linear_velocity
	# Only throw people out if more than a third of the speed changed, and not when it just scrapes a tree.
	# If you hit a parked car, it rolls away, so you only lose about half of your speed
	if velocity.length() > throw_out_speed and crash_speed > velocity.length() / 3:
		has_crashed_hard.rpc(velocity)

@rpc("call_local")
func has_crashed(crash_speed : float):
	crash.emit(crash_speed)

@rpc("call_local")
func has_crashed_hard(crash_velocity : Vector3):
	big_crash.emit(crash_velocity)
