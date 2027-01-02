extends Node3D

# Plays the sounds of the bat. Every computer does this by itself, because they all know what it is doing and how angry it is

const FADE_SPEED = 0.5 # How fast the snoring gets louder and quieter. 1 takes a second
const SWING_TIME = 0.12 # The claws swing for this many seconds before they hit
const SWOOP_HEIGHT = 12.0 # The sound of the dive starts this many meters above the ground, so it ends when it reaches you
const CATCH_TIME = 1.0 # How far into the take off the wings catch the air
const STIR_ANGER = [0.15, 0.4, 0.57, 0.7] # How angry it is when it plays each of the sounds in the Stirs node

var _stirs : int = 0 # How many of them it has played
var _wing_time : float = 0.0 # How far the animation of the wings was the last time we looked
var _is_diving : bool = false

@onready var BAT = get_parent()
@onready var SLEEP_LOOP = $SleepLoop
@onready var STIRS = $Stirs # It twitches, opens one eye, opens the other eye, and shows its teeth
@onready var WAKE_UP = $WakeUp # With the scream
@onready var WINGS = $Wings # Picks a random one of three
@onready var SWOOP = $Swoop
@onready var CLAW_SWING = $ClawSwing # Picks a random one of three
@onready var CLAW_HIT = $ClawHit # Bat.gd plays it when it hits someone
@onready var TAKE_VEHICLE = $TakeVehicle

func _physics_process(delta: float) -> void:
	fade(SLEEP_LOOP, BAT.state == BAT.SLEEP, delta)
	if BAT.state == BAT.SLEEP:
		stir()
	flap()
	dive()

# It only makes a sound when it gets angrier. It has to calm down a bit before it can play the same sound again
func stir():
	if _stirs < STIR_ANGER.size() and BAT.anger > STIR_ANGER[_stirs]:
		STIRS.get_child(_stirs).play()
		_stirs += 1
	elif _stirs > 0 and BAT.anger < STIR_ANGER[_stirs - 1] - 0.1:
		_stirs -= 1

# One sound for each time the wings go down. That is when the animation starts again
func flap():
	var animation = BAT.ANIMATION
	if not animation.current_animation in ["Take_Off", "Fly", "Carry"]:
		return
	var time = animation.current_animation_position
	if animation.current_animation != "Take_Off":
		if time < _wing_time:
			WINGS.play()
	elif BAT.state == BAT.TAKE_OFF and time >= CATCH_TIME and _wing_time < CATCH_TIME: # It also plays backwards when it lands
		WINGS.play()
	_wing_time = time

# Towards a player or a vehicle
func dive():
	var height = BAT.global_position.y - BAT.get_ground(BAT.global_position)
	var is_diving = BAT.state in [BAT.SWOOP, BAT.STEAL] and height < SWOOP_HEIGHT
	if is_diving and not _is_diving:
		SWOOP.play()
	_is_diving = is_diving

# Bat.gd calls this each time its state changes
func change_state(state : int):
	WINGS.volume_db = 3.0 if state in [BAT.CARRY, BAT.DROP] else 0.0 # A vehicle is heavy
	if state == BAT.SCREAM:
		WAKE_UP.play()
	elif state == BAT.CLAW:
		get_tree().create_timer(BAT.CLAW_HIT_TIME - SWING_TIME).timeout.connect(CLAW_SWING.play)
	elif state == BAT.CARRY:
		TAKE_VEHICLE.play()

# The loop stops when you can't hear it
func fade(sound : AudioStreamPlayer3D, on : bool, delta : float):
	sound.volume_linear = move_toward(sound.volume_linear, 1.0 if on else 0.0, FADE_SPEED * delta)
	var is_playing = sound.volume_linear > 0
	if sound.playing != is_playing:
		sound.playing = is_playing
