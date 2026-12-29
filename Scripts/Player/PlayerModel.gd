extends Node3D

# Player.glb and Player_Hands.glb have three people in them. They share the same skeleton and the same animations.
# This shows one of them and hides the others. The names are in PEOPLE in Network.gd

func show_person(person : String):
	for model in $Skeleton/Skeleton3D.get_children():
		if model is MeshInstance3D: # The belt and the hand are also in there
			model.visible = model.name.begins_with(person)
