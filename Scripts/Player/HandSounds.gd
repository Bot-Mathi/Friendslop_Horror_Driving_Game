extends Node3D

# Plays the sounds of what the player does with their hands: The things they carry, the flashlight and the book.
# This runs on everyone's computer, so your friends can hear it too. The paper with your belt is in InventoryBar.gd

var _old_carried : RigidBody3D # What was in the hands in the last frame
var _old_belt = []
var _light_was_on : bool = false
var _was_reading : bool = false

@onready var PLAYER = get_parent()
@onready var PICK_UP = $PickUp # Picks a random one of three
@onready var PICK_UP_HEAVY = $PickUpHeavy
@onready var BELT = $Belt
@onready var PUT_IN_TRUNK = $PutInTrunk
@onready var FLASHLIGHT_ON = $FlashlightOn
@onready var FLASHLIGHT_OFF = $FlashlightOff
@onready var BOOK_OPENS = $BookOpens
@onready var BOOK_CLOSES = $BookCloses
@onready var SWITCH_ON = $SwitchOn
@onready var SWITCH_OFF = $SwitchOff

func _physics_process(_delta: float) -> void:
	listen_to_hands()
	listen_to_flashlight()
	if PLAYER.is_reading != _was_reading:
		play_one(PLAYER.is_reading, BOOK_OPENS, BOOK_CLOSES)
	_was_reading = PLAYER.is_reading
	_old_carried = PLAYER.carried
	_old_belt = PLAYER.belt.duplicate()

# When you drop something, you hear it hit the ground instead (LandSounds.gd)
func listen_to_hands():
	var carried = PLAYER.carried
	if carried == _old_carried:
		return
	if carried != null and carried in _old_belt:
		BELT.play()
	elif carried != null:
		play_one(carried.is_small or carried.type == "Doll", PICK_UP, PICK_UP_HEAVY)
	elif is_instance_valid(_old_carried) and _old_carried.storage != null: # It is gone if you put it on a car
		PUT_IN_TRUNK.play()
	elif is_instance_valid(_old_carried) and _old_carried in PLAYER.belt:
		BELT.play()

func listen_to_flashlight():
	if not PLAYER.has_flashlight():
		return
	var is_on = PLAYER.carried.is_on
	if PLAYER.carried == _old_carried and is_on != _light_was_on:
		play_one(is_on, FLASHLIGHT_ON, FLASHLIGHT_OFF)
	_light_was_on = is_on

# Book.gd calls this on everyone's computer
@rpc("call_local")
func flip_switch(on : bool):
	play_one(on, SWITCH_ON, SWITCH_OFF)

func play_one(first : bool, sound : AudioStreamPlayer3D, other_sound : AudioStreamPlayer3D):
	if first:
		sound.play()
	else:
		other_sound.play()
