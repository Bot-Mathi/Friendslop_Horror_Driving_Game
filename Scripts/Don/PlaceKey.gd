extends Node3D

# Puts the key to Don's gate in a random gas station. Each gas station has a KeySpot, on the counter next to the cash register.
# This node has to be below the Map node, so the gas stations are already there.
# Everyone has the same seed, so all players get the key in the same place

@export var key : PackedScene

func _ready():
	var spots = get_tree().get_nodes_in_group("KeySpot")
	var new_key = key.instantiate()
	new_key.transform = spots.pick_random().global_transform
	add_child(new_key)
