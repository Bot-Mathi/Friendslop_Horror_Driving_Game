extends Node3D

# One place in the lobby, with a player and their vehicle.
# When the player is ready, they sit in the vehicle with the lights on. Before that, they stand next to it.
# The rollerblades stand next to the player instead, until they put them on

const VehicleChoices = preload("res://Scripts/Multiplayer/VehicleChoices.gd")
const VESPA_ANIMATIONS = preload("res://Scenes/Player/VespaAnimations.tres")
const SKATING_ANIMATIONS = preload("res://Scenes/Player/SkatingAnimations.tres")
const Skating = preload("res://Scripts/Player/Skating.gd")
const HEADLIGHT_ENERGY = 2.0 # Much weaker than in the forest, because they point right at you
const ENGINE_SOUND_SIZE = 10.0 # Louder than in the forest, because the camera is far away

var _vehicle : RigidBody3D
var _vehicle_number : int = -1 # Which vehicle in VehicleChoices.gd it is. -1 is none

@onready var PERSON = $Person
@onready var ANIMATION = $Person/AnimationPlayer
@onready var STANDING_PLACE = $StandingPlace
@onready var ROLLERBLADES_PLACE = $RollerbladesPlace
@onready var NAME_TEXT = $NameText
@onready var READY_TEXT = $NameText/ReadyText
@onready var CAR_DROPS = $CarDrops # Each of these has different sounds, and picks a random one
@onready var VESPA_DROPS = $VespaDrops
@onready var ROLLERBLADES_DROP = $RollerbladesDrop
@onready var PUT_ON = $PutOn

func _ready():
	ANIMATION.add_animation_library("Vespa", VESPA_ANIMATIONS)
	ANIMATION.add_animation_library("Skating", SKATING_ANIMATIONS)

# The choice is the same list as in Network.gd: The vehicle, the color, and if they are ready
func show_player(player_name : String, person : String, choice : Array, ready_text : String):
	show()
	PERSON.show_person(person)
	NAME_TEXT.text = player_name
	READY_TEXT.text = ready_text
	if choice[0] != _vehicle_number:
		change_vehicle(choice[0])
	_vehicle.find_child("*_Model").color = VehicleChoices.COLORS[choice[1]]
	var wears_rollerblades = has_rollerblades() and choice[2]
	PERSON.show_rollerblades(wears_rollerblades, VehicleChoices.COLORS[choice[1]])
	if has_rollerblades():
		_vehicle.visible = not wears_rollerblades
		PERSON.transform = Transform3D(Basis(), Vector3.UP * Skating.HEIGHT if wears_rollerblades else Vector3.ZERO)
		ANIMATION.play("Skating/Roll" if wears_rollerblades else "Idle")
		return

	turn_lights(choice[2])
	if choice[2]:
		sit()
	else:
		_vehicle.ENGINE_STARTS.stop() # If they get out again right away
		PERSON.transform = STANDING_PLACE.transform
		ANIMATION.play("Idle")

func change_vehicle(number : int):
	remove_vehicle()
	_vehicle_number = number
	_vehicle = VehicleChoices.VEHICLES[number].instantiate() # It is frozen until the game starts, so it just stands here
	add_child(_vehicle)
	if has_rollerblades():
		_vehicle.freeze = true # Otherwise they fall over
		_vehicle.show_outlines(false)
		_vehicle.transform = ROLLERBLADES_PLACE.transform
		return
	for wheel in _vehicle.WHEELS:
		wheel.compression = wheel.spring_length # Otherwise the wheels hang down, like when it is in the air
	for headlight in _vehicle.get_node("Lights").headlights:
		headlight.light_energy = HEADLIGHT_ENERGY
	if "Siren light" in _vehicle.switches:
		_vehicle.switches["Siren light"] = false
	_vehicle.ENGINE_STARTS.unit_size = ENGINE_SOUND_SIZE

func has_rollerblades() -> bool:
	return VehicleChoices.VEHICLES[_vehicle_number] == VehicleChoices.ROLLERBLADES

func remove_vehicle():
	if _vehicle != null:
		_vehicle.queue_free()
	_vehicle = null
	_vehicle_number = -1

# When nobody has this place
func clear():
	hide()
	remove_vehicle()

func turn_lights(on : bool):
	_vehicle.switches["Lights"] = on
	if not _vehicle.is_in_group("Vespa"):
		_vehicle.CABIN_LIGHT.visible = on # So you can see who sits there

func sit():
	PERSON.global_transform = _vehicle.find_child("seat_pos").global_transform # The first seat is the driver's
	ANIMATION.play("Vespa/Drive" if _vehicle.is_in_group("Vespa") else "Drive")

# Another vehicle or a new color drops to the ground
func play_drop():
	if has_rollerblades():
		ROLLERBLADES_DROP.play()
	elif _vehicle.is_in_group("Vespa"):
		VESPA_DROPS.play()
	else:
		CAR_DROPS.play()

func play_ready():
	if has_rollerblades():
		PUT_ON.play()
	else:
		_vehicle.ENGINE_STARTS.play()

func get_vehicle_name() -> String:
	return _vehicle.scene_file_path.get_file().get_basename().capitalize()
