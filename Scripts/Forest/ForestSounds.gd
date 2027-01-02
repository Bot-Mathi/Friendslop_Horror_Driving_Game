extends Node3D

# Plays the sounds of the forest. It follows the camera, because it is inside Ambience.tscn.
# There is a quiet wind, and now and then a tree creaks, an animal howls or a branch breaks far away.
# Sometimes the wind stops, and then the forest is completely silent for a while. It is always silent at Don's Place.
# Every computer picks its own sounds, so your friends don't hear the same owl as you

const FADE_IN_TIME = 10.0 # Seconds from the silence is over until the wind is back
const FADE_OUT_TIME = 5.0
const FAR_AWAY = 40.0 # How many meters away the animals and the branches are
const CREAK_HEIGHT = 4.0 # How high up in the tree it creaks
const IN_CAR_VOLUME = 0.5 # The forest is quieter inside a car. 1 is normal
const IN_CAR_TIME = 0.5 # Seconds it takes to get quieter when you sit down
const GARAGE_TIME = 4.0 # Seconds from you come to Don's Place until the forest is silent

@export_range(0, 1) var wind_volume : float = 0.4
@export var shortest_wind : float = 60.0 # Seconds between each time it gets silent
@export var longest_wind : float = 180.0
@export var shortest_silence : float = 15.0 # Also counts the seconds it takes the wind to stop
@export var longest_silence : float = 30.0
@export var shortest_wait : float = 15.0 # Seconds between the creaks, animals and branches
@export var longest_wait : float = 45.0

var _is_silent : bool = false
var _wind : float = 0.0 # 0 is silent, and 1 is full wind
var _volume : float = 1.0 # Lower in a car
var _garage_volume : float = 1.0 # 0 is silent, when you are at Don's Place
var _wind_timer : float = 90.0 # Seconds until the wind stops or comes back
var _sound_timer : float = 20.0 # Seconds until the next creak, animal or branch

@onready var AMBIENCE = get_parent()
@onready var WIND = $Wind
@onready var CREAK = $Creak # These three pick a random one each time
@onready var ANIMAL = $Animal
@onready var BRANCH = $Branch

func _process(delta: float) -> void:
	var camera = get_viewport().get_camera_3d()
	if camera == null: # The players are not here yet
		return

	var player = camera.owner
	var is_at_garage = player.MAP.is_at_garage(camera.global_position)
	_garage_volume = move_toward(_garage_volume, 0.0 if is_at_garage else 1.0, delta / GARAGE_TIME)

	_wind_timer -= delta
	if _wind_timer < 0 and not is_playing(): # The last sound has to end first, so nothing disturbs the silence
		_is_silent = not _is_silent
		_wind_timer = randf_range(shortest_silence, longest_silence) if _is_silent else randf_range(shortest_wind, longest_wind)
	if _is_silent:
		_wind = move_toward(_wind, 0.0, delta / FADE_OUT_TIME)
	else:
		_wind = move_toward(_wind, 1.0, delta / FADE_IN_TIME)
		_sound_timer -= delta
		if _sound_timer < 0 and _wind_timer > 0 and not is_at_garage:
			_sound_timer = randf_range(shortest_wait, longest_wait)
			play_random_sound()

	_volume = move_toward(_volume, IN_CAR_VOLUME if is_in_car(player) else 1.0, delta / IN_CAR_TIME)
	WIND.volume_linear = wind_volume * _wind * _volume * _garage_volume
	for sound in [CREAK, ANIMAL, BRANCH]:
		sound.volume_linear = _volume * _garage_volume

func play_random_sound():
	var sound = [CREAK, ANIMAL, BRANCH].pick_random()
	if sound == CREAK:
		if AMBIENCE._near_trees.is_empty():
			return
		sound.global_position = AMBIENCE._near_trees.pick_random().global_position + Vector3.UP * CREAK_HEIGHT
	else:
		sound.position = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * FAR_AWAY
	sound.play()

func is_playing() -> bool:
	return CREAK.playing or ANIMAL.playing or BRANCH.playing

# On the Vespa you are still outside
func is_in_car(player : CharacterBody3D) -> bool:
	return player.driving and not player.car.is_in_group("Vespa")
