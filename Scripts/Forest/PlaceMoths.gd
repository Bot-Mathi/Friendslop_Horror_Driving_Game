extends Node3D

# Places a swarm of moths at some of the streetlights. The moths don't like the ones that are broken or flicker.
# This node has to be below the Streetlights node

@export var streetlights : Node3D
@export var swarm : PackedScene
@export_range(0, 1) var moth_chance : float = 0.2 # How many of the steady streetlights have moths. 0 is none, 1 is all of them

func _ready():
	for streetlight in streetlights.get_children():
		var is_steady = streetlight.light.visible and not streetlight.is_processing() # Only the faulty ones run _process
		if is_steady and randf() < moth_chance:
			var new_swarm = swarm.instantiate()
			new_swarm.name = "Moths" + str(get_child_count() + 1) # It has to have the same name for everyone
			new_swarm.position = streetlight.light.global_position
			add_child(new_swarm)
