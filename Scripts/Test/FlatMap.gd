extends StaticBody3D

# Flat asphalt for testing the vehicles in daylight. Open Scenes/Test/Asphalt.tscn and press F6.
# It is in the "Road" group, so the wheels grip like they do on the roads in the forest.
# The players and the minimap ask the map for these, just like they do with MapGeneration.gd

@export var map_width : float = 1000.0 # How much of the asphalt the M map shows. You can drive further than this
@export var map_length : float = 1000.0

func get_player_start(number : int) -> Vector3:
	return Vector3(number * 1.5, 1, 0)

# There is no garage here, so you respawn at the start without a new vehicle
func get_free_garage_spot() -> int:
	return -1

func get_random_color() -> Color:
	return Color.WHITE

func get_respawn_place(_spot : int) -> Transform3D:
	return Transform3D(Basis(), get_player_start(0))
