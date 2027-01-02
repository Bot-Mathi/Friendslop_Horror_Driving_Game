extends Node3D

# Plays the sounds of the rollerblades when you have them on your feet.
# This runs on everyone's computer, so your friends can hear it too

const FADE_SPEED = 5.0 # How fast the loops get louder and quieter. 1 takes a second
const LOUD_SPEED = 12.0 # Rolling has full volume at this speed, in m/s
const LOUD_ROUGH_SPEED = 3.0 # The same on grass and dirt, where you are much slower
const PUSHES = 2 # How many times you push in the animation, once with each leg

var _old_rollerblades : RigidBody3D # What was on the feet in the last frame
var _old_leg : int = -1 # The leg that pushed in the last frame. It is -1 when you don't push

@onready var PLAYER = get_parent()
@onready var SKATING = $"../Skating"
@onready var BODY_ANIMATION = $"../Body/AnimationPlayer"
@onready var ROLL_ASPHALT = $RollAsphalt
@onready var ROLL_ROUGH = $RollRough # Grass and dirt
@onready var PUSH = $Push # Picks a random one of three
@onready var BRAKE = $Brake
@onready var PUT_ON = $PutOn
@onready var TAKE_OFF = $TakeOff

func _physics_process(delta: float) -> void:
	var speed = PLAYER.velocity.length()
	var is_rolling = is_on_wheels() and speed > 0.5
	var on_rough = is_rolling and is_on_rough()
	var on_asphalt = is_rolling and not on_rough
	fade(ROLL_ASPHALT, speed / LOUD_SPEED if on_asphalt else 0.0, delta)
	ROLL_ASPHALT.pitch_scale = lerp(0.7, 1.2, min(speed / LOUD_SPEED, 1.0))
	fade(ROLL_ROUGH, speed / LOUD_ROUGH_SPEED if on_rough else 0.0, delta)
	fade(BRAKE, speed / LOUD_SPEED + 0.3 if on_asphalt and SKATING.is_braking else 0.0, delta)

	var leg = get_pushing_leg()
	if leg != _old_leg and leg != -1 and on_asphalt:
		PUSH.play()
	_old_leg = leg

	if SKATING.rollerblades != _old_rollerblades:
		if SKATING.rollerblades != null:
			PUT_ON.play()
		elif PLAYER.carried != null: # Your hands are empty if you lost them because you died
			TAKE_OFF.play()
	_old_rollerblades = SKATING.rollerblades

# When you have them on, and stand on the ground
func is_on_wheels() -> bool:
	if SKATING.rollerblades == null or PLAYER.driving or PLAYER.is_down or PLAYER.caught_by != null:
		return false
	return PLAYER._floor_timer >= 0

# Everything else sounds like asphalt, also concrete, wood and cars
func is_on_rough() -> bool:
	SKATING.force_raycast_update()
	var ground = SKATING.get_collider()
	return ground != null and (ground.is_in_group("Grass") or ground.is_in_group("Dirt"))

# Follows the animation, so you hear it when the leg goes out to the side. 0 is the right leg and 1 is the left
func get_pushing_leg() -> int:
	if BODY_ANIMATION.current_animation != "Skating/Push":
		return -1
	var time = BODY_ANIMATION.current_animation_position / BODY_ANIMATION.current_animation_length
	return int(time * PUSHES + 0.1) % PUSHES

# The volume goes from 0 to 1. The loop stops when you can't hear it
func fade(sound : AudioStreamPlayer3D, volume : float, delta : float):
	sound.volume_linear = move_toward(sound.volume_linear, clamp(volume, 0.0, 1.0), FADE_SPEED * delta)
	var on = sound.volume_linear > 0.01
	if sound.playing != on:
		sound.playing = on
