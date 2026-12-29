extends Node3D

# Player.glb and Player_Hands.glb have three people in them. They share the same skeleton and the same animations.
# This shows one of them and hides the others. The names are in PEOPLE in Network.gd

const SHOES = ["Boot", "Sole", "RainBoot", "RainSole"] # The names of the materials on the shoes
const HIDDEN_SHOES = preload("res://Scenes/Player/Hidden_Shoes.tres")

func _ready():
	if has_node("Skeleton/Skeleton3D/Foot_L"): # Player_Hands.glb has no feet
		$Skeleton/Skeleton3D/Foot_L.visibility_changed.connect(hide_shoes) # Also when the replay shows or hides the rollerblades

func show_person(person : String):
	for model in $Skeleton/Skeleton3D.get_children():
		if model is MeshInstance3D: # The belt and the hand are also in there
			model.visible = model.name.begins_with(person)

# The rollerblades on both feet. They are always there, but hidden when you don't wear any
func show_rollerblades(on : bool, color : Color = Color.WHITE):
	for foot in [$Skeleton/Skeleton3D/Foot_L, $Skeleton/Skeleton3D/Foot_R]:
		foot.visible = on
		foot.get_node("Rollerblade").color = color

# The rollerblades are thinner than the shoes, so you can't have both at once
func hide_shoes():
	var wears_rollerblades = $Skeleton/Skeleton3D/Foot_L.visible
	for model in $Skeleton/Skeleton3D.get_children():
		if model is MeshInstance3D:
			for i in model.mesh.get_surface_count():
				if model.mesh.surface_get_material(i).resource_name in SHOES:
					model.set_surface_override_material(i, HIDDEN_SHOES if wears_rollerblades else null)
