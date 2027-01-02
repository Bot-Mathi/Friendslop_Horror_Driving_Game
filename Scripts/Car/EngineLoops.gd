extends Node3D

# The sound of a car's engine while it runs. There are three recordings: One where it idles, one in the middle and one where it turns fast.
# You only hear the two that are closest to how fast it turns now, and they are pitched so they fit together.
# Each recording has two loops: Soft is without throttle, and Hard is with full throttle

const THROTTLE_TIME = 0.08 # Seconds it takes to go from Soft to Hard, so it doesn't click
const FADE_CURVE = 0.7 # Below 1 keeps it loud when it is halfway between two loops

# The engine sounds slower than the rpm in Vehicle.gd, so it never gets shrill
@export var lowest_rpm : float = 780.0 # When it idles
@export var highest_rpm : float = 4150.0 # At max_rpm
@export var loop_rpm : Array[float] = [780.0, 1495.0, 3448.0] # How fast it turns in the recordings: Idle, middle and fast

var _throttle : float = 0.0

@onready var SOFT = [$IdleSoft, $MiddleSoft, $FastSoft]
@onready var HARD = [$IdleHard, $MiddleHard, $FastHard]

# They always play, but they are paused when the engine is off. Soft and Hard have to play at the same time, or they don't fit together
func play():
	for loop in SOFT + HARD:
		loop.play()

# how_fast is 0 when the engine idles, and 1 at max_rpm
func play_loops(how_fast : float, throttle : float, volume : float, delta : float):
	var rpm = lerp(lowest_rpm, highest_rpm, how_fast)
	_throttle = move_toward(_throttle, throttle, delta / THROTTLE_TIME)
	for i in loop_rpm.size():
		var pitch = rpm / loop_rpm[i]
		var loop_volume = volume * pow(get_closeness(i, rpm), FADE_CURVE)
		change_loop(SOFT[i], pitch, loop_volume * pow(1.0 - _throttle, FADE_CURVE), volume == 0)
		change_loop(HARD[i], pitch, loop_volume * pow(_throttle, FADE_CURVE), volume == 0)

# 1 when the engine turns just as fast as in the recording. It goes down to 0 at the recording before it and the one after it
func get_closeness(i : int, rpm : float) -> float:
	var next = i - 1 if rpm < loop_rpm[i] else i + 1
	if next < 0 or next == loop_rpm.size(): # Slower than the first one, or faster than the last one
		return 1.0
	return clamp(inverse_lerp(loop_rpm[next], loop_rpm[i], rpm), 0.0, 1.0)

func change_loop(loop : AudioStreamPlayer3D, pitch : float, volume : float, is_off : bool):
	loop.pitch_scale = pitch
	loop.volume_linear = volume
	loop.max_db = loop.volume_db # So you can also hear the throttle when you sit right next to it
	loop.stream_paused = is_off
