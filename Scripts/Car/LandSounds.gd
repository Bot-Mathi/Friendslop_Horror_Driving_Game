extends Node3D

# Plays a sound when a loose part hits the ground, or when something hits the part (Part.tscn).
# Everyone lets the parts fly on their own computer, so each computer also plays the sound by itself

const LAND_SPEED = 1.5 # You only hear it when the speed changes this much at once, in m/s
const LOUD_SPEED = 8.0 # This much has full volume

var _last_velocity : Vector3
var _was_loose : bool = false # If it was loose in the last frame too. When you drop it, it also changes speed

@onready var PART = get_parent()
@onready var METAL = $PartLandsMetal
@onready var WHEEL = $PartLandsWheel
@onready var SMALL = $PartLandsSmall

func _physics_process(_delta: float) -> void:
	var lost_speed = _last_velocity.distance_to(PART.linear_velocity)
	var is_loose = not PART.freeze # It is frozen when someone has it
	var has_landed = is_loose and _was_loose and lost_speed > LAND_SPEED
	_last_velocity = PART.linear_velocity
	_was_loose = is_loose
	if not has_landed or PART.type == "Doll": # The doll is soft
		return

	var sound = METAL
	if PART.type == "Wheel":
		sound = WHEEL
	elif PART.is_small:
		sound = SMALL
	if not sound.playing: # The sounds already have the small bounces in them
		sound.volume_linear = min(lost_speed / LOUD_SPEED, 1.0)
		sound.play()
