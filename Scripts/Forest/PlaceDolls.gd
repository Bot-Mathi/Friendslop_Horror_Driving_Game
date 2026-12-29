extends Node3D

# Places the dolls at the edge of random roads. This node has to be below the Map node

@export var map : Node3D
@export var doll : PackedScene
@export_range(0, 10) var fewest_dolls : int = 1 # The seed chooses a random amount between these two
@export_range(0, 10) var most_dolls : int = 3
@export var distance_to_road : float = 0.7 # Meters from the edge of the road
@export var garage_distance : float = 80.0 # They never start closer to Don's garage than this
@export var start_distance : float = 90.0 # The same for where the players start

func _ready():
	for i in randi_range(fewest_dolls, most_dolls):
		var new_doll = doll.instantiate()
		new_doll.name = "Doll" + str(i + 1) # It has to have the same name for everyone
		new_doll.map = map
		new_doll.position = map.get_ground_point(get_random_place()) + Vector3.UP * new_doll.HALF_HEIGHT
		new_doll.rotation.y = randf_range(0, TAU)
		add_child(new_doll)

func get_random_place() -> Vector2:
	while true:
		var pos = map.get_road_side(randi() % map._road_points.size(), [-1, 1].pick_random(), distance_to_road)
		if is_free(pos):
			return pos
	return Vector2.ZERO # It never gets here, but Godot wants it

func is_free(pos : Vector2) -> bool:
	var start = map.get_player_start(0)
	if pos.distance_to(Vector2(start.x, start.z)) < start_distance or pos.distance_to(map._building_positions[0]) < garage_distance:
		return false
	return map.is_inside(pos) and map._road_distances[map.get_index_near(pos)] > map.road_width / 2 # Not out on another road
