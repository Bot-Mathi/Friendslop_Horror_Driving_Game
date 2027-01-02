extends Node3D

# A light that can be broken, or faulty. This is what a faulty one does, again and again:
# ON. It shines like all the others
# FLICKERING. It blinks. This also happens when it comes back after it was off
# OFF. It is dark for a long time, and then it doesn't protect you from the Thin One
# The host decides when it changes, and change_state tells the others, so everyone sees the same

enum {ON, FLICKERING, OFF}

@export var broken_chance : float = 0.25 # 0 is never, 1 is always
@export var flicker_chance : float = 0.35 # How many are faulty

@export_group("Faulty lights")
@export var off_chance : float = 0.25 # Each time it changes, this is the chance that it turns off
@export var min_on_time : float = 10.0 # Seconds
@export var max_on_time : float = 40.0
@export var min_flicker_time : float = 3.0
@export var max_flicker_time : float = 8.0
@export var min_off_time : float = 15.0
@export var max_off_time : float = 45.0

@export_group("Nodes")
@export var light : Light3D
@export var light_beam : MeshInstance3D
@export var glass : MeshInstance3D
@export var glowing_glass : Material

var state : int = FLICKERING
var _state_timer : float = INF # Seconds until the state changes. It only flickers until the game starts, also in the lobby
var _flicker_timer : float = 0.0

@onready var HUM = $LightSounds/Hum # Very quiet, so you only hear it close to the light
@onready var BLINK = $LightSounds/Blink # Picks a random one of four

func _ready():
	light.add_to_group("Light") # The Thin One is afraid of these
	var luck = randf()
	var is_broken = luck < broken_chance
	var is_flickering = not is_broken and luck < broken_chance + flicker_chance

	turn_on(not is_broken)
	set_process(is_flickering) # Only the faulty lights need to run _process
	Network.everyone_loaded.connect(start)

func start():
	_state_timer = 0.0

func _process(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0 and multiplayer.is_server():
		change_state.rpc(get_next_state())
	if state == FLICKERING:
		flicker(delta)

func get_next_state() -> int:
	if state != OFF and randf() < off_chance:
		return OFF
	return ON if state == FLICKERING else FLICKERING

@rpc("call_local")
func change_state(new_state : int):
	state = new_state
	turn_on(state != OFF)
	match state:
		ON:
			_state_timer = randf_range(min_on_time, max_on_time)
		FLICKERING:
			_state_timer = randf_range(min_flicker_time, max_flicker_time)
		OFF:
			_state_timer = randf_range(min_off_time, max_off_time)

func flicker(delta : float):
	_flicker_timer -= delta
	if _flicker_timer <= 0:
		turn_on(not light.visible)
		if light.visible:
			BLINK.play()
		# Mostly quick blinks, but sometimes it stays on for a while
		_flicker_timer = randf_range(0.03, 0.15)
		if light.visible and randf() < 0.3:
			_flicker_timer = randf_range(0.5, 4.0)

func turn_on(on : bool):
	light.visible = on
	light_beam.visible = on
	glass.material_override = glowing_glass if on else null
	if not on:
		HUM.stop()
	elif not HUM.playing:
		HUM.play(randf() * HUM.stream.get_length()) # Otherwise all the lights would hum in the same rhythm
