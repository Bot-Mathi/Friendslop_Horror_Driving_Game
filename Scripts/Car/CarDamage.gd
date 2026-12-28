extends Node

# The car gets damaged when it crashes. The faster the crash, the more damage.
# Speeds are in meters per second. Multiply by 3.6 to get km/h.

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
	# Brakes and tires slow the car down a little at a time.
	# So when it loses a lot of speed all at once, it has hit something
	var lost_velocity = _last_velocity - CAR.linear_velocity
	lost_velocity.y = 0 # Landing after a jump is not a crash
	var crash_speed = lost_velocity.length()

	if crash_speed > safe_speed:
		take_damage((crash_speed - safe_speed) * damage_per_speed)
		crash.emit(crash_speed)
	# Only throw people out if the car lost more than half its speed, and not when it just scrapes a tree
	var speed = _last_velocity.length()
	if speed > throw_out_speed and crash_speed > speed / 2:
		big_crash.emit(_last_velocity)

	_last_velocity = CAR.linear_velocity

func take_damage(damage : float):
	health = max(health - damage, 0.0)
	CAR.engine_power = lerp(lowest_engine_power, 1.0, health / max_health)

	if health == 0:
		CAR.engine_power = 0.0
		CAR.ENGINE_SOUND.stop()
