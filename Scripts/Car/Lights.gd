extends Node3D

# The lamps on the car and the Vespa. The back lights get brighter when you brake.
# Everyone sees it, because the Synchronizer sends the brake to the others

const GLOWING_LAMP = preload("res://Scenes/Car/Glowing_Lamp.tres")
const GLOWING_BACK_LIGHT = preload("res://Scenes/Car/Glowing_BackLight.tres")
const GLOWING_BRAKE_LIGHT = preload("res://Scenes/Car/Glowing_BrakeLight.tres")

@export var turned_on : bool = true # Turn it off for a parked car. It turns on when someone drives
@export var back_light_energy : float = 0.5 # How much the red light shines on the ground
@export var brake_light_energy : float = 3.0

@export_group("Nodes")
@export var vehicle : RigidBody3D
@export var headlights : Array[SpotLight3D]
@export var lamps : Array[MeshInstance3D] # The glass in the headlights, in the same order as the headlights
@export var back_lights : MeshInstance3D # The red glass in the back
@export var red_light : SpotLight3D

func _process(_delta: float) -> void:
	if vehicle.driver != 0:
		turned_on = true

	var is_on = turned_on and vehicle.PARTS.has_part("Battery")
	for i in headlights.size():
		var is_missing = lamps[i].get_parent() in vehicle.PARTS.missing
		headlights[i].visible = is_on and not is_missing
		if not is_missing:
			lamps[i].material_override = GLOWING_LAMP if is_on else null

	red_light.visible = is_on
	if not is_on:
		back_lights.material_override = null
	elif vehicle.brake > 0 or vehicle.handbrake_held:
		back_lights.material_override = GLOWING_BRAKE_LIGHT
		red_light.light_energy = brake_light_energy
	else:
		back_lights.material_override = GLOWING_BACK_LIGHT
		red_light.light_energy = back_light_energy
