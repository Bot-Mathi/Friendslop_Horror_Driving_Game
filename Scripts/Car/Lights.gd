extends Node3D

# The lamps on the car and the Vespa. The back lights get brighter when you brake.
# Everyone sees it, because the Synchronizer sends the brake to the others

const DIM = 0.5 # Half as strong as normal

const GLOWING_LAMP = preload("res://Scenes/Car/Glowing_Lamp.tres")
const GLOWING_BACK_LIGHT = preload("res://Scenes/Car/Glowing_BackLight.tres")
const GLOWING_BRAKE_LIGHT = preload("res://Scenes/Car/Glowing_BrakeLight.tres")

@export var back_light_energy : float = 0.5 # How much the red light shines on the ground
@export var brake_light_energy : float = 3.0

@export_group("Nodes")
@export var vehicle : RigidBody3D
@export var headlights : Array[SpotLight3D]
@export var lamps : Array[MeshInstance3D] # The glass in the headlights, in the same order as the headlights
@export var back_lights : MeshInstance3D # The red glass in the back
@export var red_light : SpotLight3D

var _full_energy : float # How strong the headlights are without moths on them
var _full_range : float

func _ready():
	_full_energy = headlights[0].light_energy
	_full_range = headlights[0].spot_range
	for headlight in headlights:
		headlight.add_to_group("Light") # The Thin One is afraid of these

func _process(_delta: float) -> void:
	# They turn on when someone drives, and off in the book. An EMP makes them flicker, and go out one by one
	for i in headlights.size():
		var is_on = vehicle.ELECTRICITY.is_lamp_on(i)
		var is_missing = lamps[i].get_parent() in vehicle.PARTS.missing
		headlights[i].visible = is_on and not is_missing
		if not is_missing:
			lamps[i].material_override = GLOWING_LAMP if is_on else null

	red_light.visible = vehicle.ELECTRICITY.is_lamp_on(headlights.size())
	if not red_light.visible:
		back_lights.material_override = null
	elif vehicle.brake > 0 or vehicle.handbrake_held:
		back_lights.material_override = GLOWING_BRAKE_LIGHT
		red_light.light_energy = brake_light_energy
	else:
		back_lights.material_override = GLOWING_BACK_LIGHT
		red_light.light_energy = back_light_energy

# The moths sit on the headlights, so less light comes out. 1 is full strength.
# The light doesn't reach as far either, and when it is weaker than DIM, the Thin One is not afraid of it
func dim(strength : float):
	for headlight in headlights:
		headlight.light_energy = _full_energy * strength
		headlight.spot_range = _full_range * lerp(0.25, 1.0, strength)
		if strength < DIM:
			headlight.remove_from_group("Light")
		else:
			headlight.add_to_group("Light")

# The glass in the headlights that are still on the car. If all of them are gone, it is the places where they were
func get_lamps() -> Array:
	var lamps_left = lamps.filter(func(lamp): return not lamp.get_parent() in vehicle.PARTS.missing)
	return lamps if lamps_left.is_empty() else lamps_left
