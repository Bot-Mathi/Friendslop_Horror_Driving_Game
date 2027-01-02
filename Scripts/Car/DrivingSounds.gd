extends Node3D

# Plays the sounds the vehicle makes while it drives. The engine is in Vehicle.gd.
# This runs on everyone's computer, so everyone can hear the car

const FADE_SPEED = 5.0 # How fast the loops get louder and quieter. 1 takes a second
const LOUD_SPEED = 20.0 # The tires have full volume at this speed, in m/s. 20 is 72 km/h
const SLIDE_SPEED = 3.0 # The tires screech when they slide faster than this
const LOUD_SLIDE_SPEED = 10.0
const WIND_SPEED = 10.0 # You can hear the wind above this speed
const LOUD_WIND_SPEED = 35.0
const LANDING_TIME = 0.3 # The wheels have to be in the air for this many seconds
const LOUD_FALL_SPEED = 8.0 # Landing has full volume when it falls this fast

var _air_time : float = -2.0 # Seconds since a wheel touched the ground. Below 0 at first, so it is silent when the game puts the car on the ground
var _fall_speed : float = 0.0
var _old_gear : int = 1
var _old_wiper_timer : float = 0.0

@onready var CAR = get_parent()
@onready var TIRES = {"Road": $TiresAsphalt, "Dirt": $TiresDirt, "Grass": $TiresGrass} # The same names as the grounds in wheel.gd
@onready var TIRE_SCREECH = $TireScreech
@onready var SCRAPING = $Scraping
@onready var WIND = $Wind
@onready var LANDING = $Landing # Picks a random one of three
@onready var GEAR_SHIFT = $GearShift
@onready var WIPER = $WiperSound # Not just "Wiper", because then CarParts.gd thinks it is a part
@onready var SMOKING_ENGINE = $SmokingEngine

func _physics_process(delta: float) -> void:
	if CAR.is_resting():
		return
	var speed = CAR.linear_velocity.length()
	var ground = get_ground()
	var is_driving = ground != "" and speed > 1.0

	for type in TIRES:
		fade(TIRES[type], speed / LOUD_SPEED if is_driving and type == ground else 0.0, delta)
		TIRES[type].pitch_scale = lerp(0.75, 1.15, min(speed / LOUD_SPEED, 1.0))
	fade(TIRE_SCREECH, inverse_lerp(SLIDE_SPEED, LOUD_SLIDE_SPEED, get_slide_speed()) if is_driving and ground == "Road" else 0.0, delta)
	var is_scraping = CAR.WHEELS.any(func(wheel): return wheel.is_missing())
	fade(SCRAPING, speed / LOUD_SPEED + 0.3 if is_driving and is_scraping else 0.0, delta)
	fade(WIND, inverse_lerp(WIND_SPEED, LOUD_WIND_SPEED, speed), delta)
	fade(SMOKING_ENGINE, 1.0 if CAR.is_on("Engine") and not CAR.PARTS.has_part("Hood") else 0.0, delta)

	land(ground != "", delta)
	if CAR.gear != _old_gear and CAR.is_on("Engine"):
		GEAR_SHIFT.play()
	_old_gear = CAR.gear
	if CAR._wiper_timer > 0 and _old_wiper_timer == 0: # Once for each time it goes up and down
		WIPER.play()
	_old_wiper_timer = CAR._wiper_timer

# The ground under the first wheel that touches it. It is empty when the car is in the air
func get_ground() -> String:
	for wheel in CAR.WHEELS:
		if wheel.is_colliding() and not wheel.is_missing():
			return wheel.GROUNDS.find_key(wheel.get_ground())
	return ""

# How fast the back wheels slide over the road. The handbrake locks them, so then they slide as fast as the car drives.
# Without it, only sideways counts, so you hear a drift, but not when you speed up or brake
func get_slide_speed() -> float:
	if CAR.handbrake_on:
		return CAR.linear_velocity.length()
	var from_middle = CAR.BACK_WHEELS[0].global_position - CAR.global_position
	var velocity = CAR.linear_velocity + CAR.angular_velocity.cross(from_middle)
	return abs(velocity.dot(CAR.global_basis.x))

func land(is_on_ground : bool, delta : float):
	if is_on_ground:
		if _air_time > LANDING_TIME and _fall_speed > 1.0: # Otherwise you only picked up the Vespa
			LANDING.volume_linear = clamp(_fall_speed / LOUD_FALL_SPEED, 0.3, 1.0)
			LANDING.play()
		_air_time = 0.0
	else:
		_air_time += delta
		_fall_speed = -CAR.linear_velocity.y

# The volume goes from 0 to 1. The loop stops when you can't hear it
func fade(sound : AudioStreamPlayer3D, volume : float, delta : float):
	sound.volume_linear = move_toward(sound.volume_linear, clamp(volume, 0.0, 1.0), FADE_SPEED * delta)
	var on = sound.volume_linear > 0.01
	if sound.playing != on:
		sound.playing = on
