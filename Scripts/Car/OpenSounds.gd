extends Node3D

# Plays the sounds of everything that opens and closes: The doors, the hood, the trunk and the handbrake.
# It looks at how they move, so it also works when you use the switches in the book

var _open_things = [] # The doors, the hood and the trunk that are open right now
var _handbrake_was_on : bool = true

@onready var CAR = get_parent()
@onready var DOOR_OPENS = $DoorOpens # Picks a random one of two
@onready var DOOR_CLOSES = $DoorCloses
@onready var HOOD_OPENS = $HoodOpens
@onready var HOOD_CLOSES = $HoodCloses
@onready var TRUNK_OPENS = $TrunkOpens
@onready var TRUNK_CLOSES = $TrunkCloses
@onready var HANDBRAKE_ON = $HandbrakeOn
@onready var HANDBRAKE_OFF = $HandbrakeOff

func _physics_process(_delta: float) -> void:
	if CAR.is_resting():
		return
	listen_to(CAR.HOOD, CAR.HOOD.get_child(0).rotation.x, HOOD_OPENS, HOOD_CLOSES)
	if CAR.STORAGE.lid != null: # The crate on the Vespa has no lid
		listen_to(CAR.STORAGE.lid, CAR.STORAGE.lid.rotation.x, TRUNK_OPENS, TRUNK_CLOSES)
	if "DOOR_LEFT" in CAR: # The Vespa has no doors, and no lever
		for door in [CAR.DOOR_LEFT, CAR.DOOR_RIGHT]:
			listen_to(door, door.get_child(0).rotation.y, DOOR_OPENS, DOOR_CLOSES)
		if CAR.handbrake_on != _handbrake_was_on:
			var sound = HANDBRAKE_ON if CAR.handbrake_on else HANDBRAKE_OFF
			sound.play()
		_handbrake_was_on = CAR.handbrake_on

# It opens when it starts to turn, and it is closed when it is all the way back. You don't hear it if it fell off
func listen_to(thing : Node3D, angle : float, opens : AudioStreamPlayer3D, closes : AudioStreamPlayer3D):
	var is_open = abs(angle) > 0.01
	if is_open == (thing in _open_things):
		return
	if is_open:
		_open_things.append(thing)
	else:
		_open_things.erase(thing)
	if not thing in CAR.PARTS.missing:
		var sound = opens if is_open else closes
		sound.play()
