extends Node3D

# Plays the sounds of the policeman. Every computer does this by itself, because they all know what he is doing.
# The tazer has its own sounds (Tazer.gd)

const STEP_VOLUME = 1.5 # 1 is the same as the player
const RIBS_OPEN_TIME = 2.25 # These are seconds into the "Kill" animation
const PULL_IN_TIME = 4.9 # The spider legs come out
const RIBS_CLOSE_TIME = 9.55

var _foot : int = 0 # The foot he stands on. 0 is the left one, 1 is the right one
var _old_time : float = 0.0 # How long he had been in his state in the last frame

@onready var POLICEMAN = get_parent()
@onready var FOOTSTEPS = $Footsteps
@onready var GRAB = $Grab
@onready var RIBS_OPEN = $RibsOpen
@onready var PULL_IN = $PullIn
@onready var RIBS_CLOSE = $RibsClose
@onready var KNOCKED_OVER = $KnockedOver
@onready var GET_UP = $GetUp

func _physics_process(_delta: float) -> void:
	var animation = POLICEMAN.ANIMATION
	if animation.current_animation in ["Walk", "Run"]: # Each foot hits the ground once each time they play
		var foot = int(animation.current_animation_position / animation.current_animation_length * 2) % 2
		if foot != _foot:
			FOOTSTEPS.play_step(STEP_VOLUME)
		_foot = foot

	if POLICEMAN.state == POLICEMAN.KILL:
		play_at(RIBS_OPEN_TIME, RIBS_OPEN)
		play_at(PULL_IN_TIME, PULL_IN)
		play_at(RIBS_CLOSE_TIME, RIBS_CLOSE)
	_old_time = POLICEMAN._time

func play_at(time : float, sound : AudioStreamPlayer3D):
	if _old_time < time and POLICEMAN._time >= time:
		sound.play()

# Policeman.gd calls this each time his state changes
func change_state(state : int):
	RIBS_OPEN.stop() # A car can hit him in the middle of the kill
	PULL_IN.stop()
	if state == POLICEMAN.KNOCKED_OVER:
		KNOCKED_OVER.play()
	elif state == POLICEMAN.GET_UP:
		GET_UP.play()
