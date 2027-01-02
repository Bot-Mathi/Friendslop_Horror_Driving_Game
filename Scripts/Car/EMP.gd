extends Node3D

# The EMP on the police car. First it charges, so the players have time to turn off their car.
# Then a ring of blue light rolls out along the ground, and it kills every car that is turned on.
# This is only how it looks and sounds. PoliceCar.gd starts it, and kills the cars. Electricity.gd is what you see on them

@export var charge_time : float = 2.0 # It fits the sound
@export var ring_speed : float = 20.0 # Meters per second
@export var quiet_time : float = 3.0 # Seconds after the blast without siren and lights on the roof

var _time : float = INF # Seconds since it started to charge

@onready var CAR = get_parent()
@onready var SPARKS = $Sparks
@onready var LIGHT = $Light
@onready var RING = $Ring # It stays where the blast was, when the police car drives on
@onready var SOUND = $Sound

func start():
	_time = 0.0
	SOUND.play()

func stop():
	_time = INF
	SOUND.stop()

func is_charging() -> bool:
	return _time < charge_time

func is_spreading() -> bool:
	return not is_charging() and get_radius() < CAR.light_range

func is_quiet() -> bool:
	return not is_charging() and _time < charge_time + quiet_time

# How far the ring has reached
func get_radius() -> float:
	return max(_time - charge_time, 0.0) * ring_speed

# The siren gets deeper while it charges
func get_siren_pitch() -> float:
	return lerp(1.0, 0.4, _time / charge_time) if is_charging() else 1.0

func _physics_process(delta: float) -> void:
	_time += delta
	SPARKS.emitting = is_charging()
	LIGHT.visible = is_charging() or is_spreading()
	RING.visible = is_spreading()
	if is_charging():
		LIGHT.light_energy = randf_range(0.0, 10.0) * _time / charge_time # It flickers more and more
		RING.global_position = global_position
	elif is_spreading():
		LIGHT.light_energy = 10.0 * (1.0 - get_radius() / CAR.light_range)
		RING.set_instance_shader_parameter("radius", get_radius())
