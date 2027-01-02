extends Node3D

# Plays the sounds of the Thin One. Every computer does this by itself, because they all know what he is doing

const FADE_SPEED = 2.0 # How fast the loops get louder and quieter. 1 takes a second

var _foot : int = 0 # The foot he stands on. Each of them hits the ground once each time the animation plays

@onready var THIN_ONE = get_parent()
@onready var FOOTSTEPS = $Footsteps # Picks a random one of five
@onready var CLOSE_LOOP = $CloseLoop # You can only hear it near him
@onready var ATTACK = $Attack
@onready var AFRAID = $Afraid
@onready var REACH = $Reach
@onready var GRAB = $Grab # ThinOne.gd plays it when he catches someone
@onready var DRAG_LOOP = $DragLoop
@onready var FLEE = $Flee

func _physics_process(delta: float) -> void:
	fade(CLOSE_LOOP, not THIN_ONE.state in [THIN_ONE.ATTACK, THIN_ONE.GRAB, THIN_ONE.DRAG], delta)
	fade(DRAG_LOOP, THIN_ONE.state == THIN_ONE.DRAG, delta)
	if THIN_ONE.ANIMATION.current_animation in ["Creep", "Drag"]:
		var foot = get_foot()
		if foot != _foot:
			FOOTSTEPS.play()
		_foot = foot

# When he creeps, the feet hit the ground at the start and in the middle of the animation. When he drags, it is a quarter later
func get_foot() -> int:
	var animation = THIN_ONE.ANIMATION
	var time = animation.current_animation_position / animation.current_animation_length
	if animation.current_animation == "Drag":
		time += 0.25
	return int(time * 2) % 2

# ThinOne.gd calls this each time his state changes
func change_state(state : int):
	if state == THIN_ONE.ATTACK:
		ATTACK.play()
	elif state == THIN_ONE.GRAB:
		REACH.play()
	elif state == THIN_ONE.FLINCH or state == THIN_ONE.FLEE:
		ATTACK.stop() # The light can hit him in the middle of these
		REACH.stop()
		if state == THIN_ONE.FLINCH:
			AFRAID.play()
		else:
			FLEE.play()

# The loop stops when you can't hear it
func fade(sound : AudioStreamPlayer3D, on : bool, delta : float):
	sound.volume_linear = move_toward(sound.volume_linear, 1.0 if on else 0.0, FADE_SPEED * delta)
	var is_playing = sound.volume_linear > 0
	if sound.playing != is_playing:
		sound.playing = is_playing
