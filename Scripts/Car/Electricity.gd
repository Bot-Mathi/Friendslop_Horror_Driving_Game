extends Node3D

# What you see when the electricity in the vehicle goes crazy.
# While an EMP charges close to it, the lights flicker. When the battery dies, sparks fly and the lights go out one by one.
# A car with a dead battery smokes a little and has a spark now and then, so your friends can see which car needs help.
# When a tazer stuns the car, it looks the same until the car works again

const DIE_TIME = 1.2 # Seconds with a lot of sparks
const LAMP_TIME = 0.35 # Seconds between each lamp that goes out

var is_dark : bool = false # The lights blink off for a moment

var _time : float = INF # Seconds since the battery died
var _was_dead : bool = false
var _was_lit : bool = false # If the lights were on right before the battery died
var _was_running : bool = false # The same for the engine
var _spark_timer : float = 0.0

@onready var CAR = get_parent()
@onready var SPARKS = $Sparks
@onready var SMOKE = $Smoke
@onready var LIGHT = $Light
@onready var SPARK_SOUND = $SparkSound
@onready var ENGINE_DIES_SOUND = $EngineDiesSound

func _process(delta: float) -> void:
	_time += delta
	var is_dead = CAR.PARTS.battery_is_dead or CAR.stun_time > 0
	if is_dead and not _was_dead:
		_time = 0.0
		if _was_running:
			ENGINE_DIES_SOUND.play()
	_was_dead = is_dead
	_was_lit = CAR.is_on("Lights") if not is_dead else _was_lit
	_was_running = CAR.is_on("Engine") if not is_dead else _was_running

	SMOKE.emitting = is_dead
	LIGHT.light_energy = move_toward(LIGHT.light_energy, 0.0, 20 * delta)

	_spark_timer -= delta
	if _time < DIE_TIME or is_close_to_emp():
		if _spark_timer < 0:
			_spark_timer = randf_range(0.08, 0.25)
			is_dark = not is_dark
			spark()
	else:
		is_dark = false
		if is_dead and _spark_timer < 0:
			_spark_timer = randf_range(3, 7)
			spark()

func spark():
	SPARKS.restart()
	LIGHT.light_energy = 3.0
	SPARK_SOUND.pitch_scale = randf_range(0.8, 1.3)
	SPARK_SOUND.play()

# It is charging, and this car dies if you don't turn it off
func is_close_to_emp() -> bool:
	for police in get_tree().get_nodes_in_group("Police"):
		if police.EMP.is_charging() and police.can_hit(CAR):
			return true
	return false

# Lights.gd asks for each lamp. The first lamp has number 0, and goes out first
func is_lamp_on(number : int) -> bool:
	var is_on = CAR.is_on("Lights") or (_was_lit and _time < LAMP_TIME * (number + 1))
	return is_on and not is_dark
