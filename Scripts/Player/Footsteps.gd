extends RayCast3D

# Plays the sound of one step. The raycast sees which ground it is on. The players and the policemen use it

@export var pitch : float = 1.0 # Lower sounds heavier

@onready var ASPHALT = $Asphalt # Each of these has five different steps, and picks a random one
@onready var DIRT = $Dirt
@onready var GRASS = $Grass

func play_step(volume : float = 1.0):
	force_raycast_update()
	var ground = get_collider()
	var step = ASPHALT # Also on concrete, wood and cars
	if ground != null and ground.is_in_group("Dirt"):
		step = DIRT
	elif ground != null and ground.is_in_group("Grass"):
		step = GRASS
	step.pitch_scale = pitch
	step.volume_linear = volume
	step.play()
