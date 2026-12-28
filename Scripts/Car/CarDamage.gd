extends Node

# The car gets damaged when it crashes. The faster the crash, the more damage.
# Speeds are in meters per second. Multiply by 3.6 to get km/h.
# Only the computer that moves the car looks for crashes, and then it tells everyone

signal crash(crash_speed : float) # Every crash that damages the car
signal big_crash(crash_velocity : Vector3) # Throws everyone out of the car

@export var max_health : float = 100.0
@export var safe_speed : float = 3.0 # Crashes slower than this do nothing
@export var damage_per_speed : float = 4.0 # Damage for each m/s above safe_speed
@export var throw_out_speed : float = 22.2 # Drive faster than this (80 km/h) when you crash, and you fly out of the car
@export var lowest_engine_power : float = 0.35 # Engine power right before the car is completely broken

var _last_velocity : Vector3

@onready var CAR = get_parent()
@onready var health : float = max_health

func _physics_process(_delta: float) -> void:
	if not is_multiplayer_authority() or CAR.freeze:
		_last_velocity = CAR.network_velocity # So it is ready if you become the driver
		return

	# Brakes and tires slow the car down a little at a time.
	# So when it loses a lot of speed all at once, it has hit something
	var lost_velocity = _last_velocity - CAR.linear_velocity
	lost_velocity.y = 0 # Landing after a jump is not a crash
	var crash_speed = lost_velocity.length()

	if crash_speed > safe_speed:
		has_crashed.rpc(crash_speed)
	# People fly the way they were driving. If something hit them while they stood still, they fly the way it pushed them
	var velocity = _last_velocity
	if CAR.linear_velocity.length() > velocity.length():
		velocity = CAR.linear_velocity
	# Only throw people out if more than half of the speed changed, and not when it just scrapes a tree
	if velocity.length() > throw_out_speed and crash_speed > velocity.length() / 2:
		has_crashed_hard.rpc(velocity)

	_last_velocity = CAR.linear_velocity

@rpc("call_local")
func has_crashed(crash_speed : float):
	take_damage((crash_speed - safe_speed) * damage_per_speed)
	crash.emit(crash_speed)

@rpc("call_local")
func has_crashed_hard(crash_velocity : Vector3):
	big_crash.emit(crash_velocity)

func take_damage(damage : float):
	health = max(health - damage, 0.0)
	CAR.engine_power = lerp(lowest_engine_power, 1.0, health / max_health)

	if health == 0:
		CAR.engine_power = 0.0
		CAR.ENGINE_SOUND.stop()
