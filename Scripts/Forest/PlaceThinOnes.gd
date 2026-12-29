extends Node3D

# Places the Thin Ones between the trees. This node has to be below the Map node.
# They also ask it where the forest and the roads are

@export var map : Node3D
@export var thin_one : PackedScene
@export_range(0, 10) var thin_one_count : int = 3
@export var garage_distance : float = 80.0 # They never go closer to Don's garage than this, and don't hunt you there
@export var start_distance : float = 90.0 # The same for where the players start
@export var tree_room : float = 1.5 # Meters to the nearest tree

func _ready():
	for i in thin_one_count:
		var new_thin_one = thin_one.instantiate()
		new_thin_one.name = "ThinOne" + str(i + 1) # It has to have the same name for everyone
		new_thin_one.position = map.get_ground_point(get_random_place())
		new_thin_one.rotation.y = randf_range(0, TAU)
		add_child(new_thin_one)

func get_random_place() -> Vector2:
	var start = map.get_player_start(0)
	while true:
		var pos = Vector2(randf_range(-0.5, 0.5) * map.map_width, randf_range(-0.5, 0.5) * map.map_length)
		if is_free(pos) and pos.distance_to(Vector2(start.x, start.z)) > start_distance:
			return pos
	return Vector2.ZERO # It never gets here, but Godot wants it

# Is this a place in the forest where he can stand?
func is_free(pos : Vector2) -> bool:
	if not map.is_inside(pos) or is_near_garage(Vector3(pos.x, 0, pos.y)):
		return false
	var i = map.get_index_near(pos)
	if map._road_distances[i] < map.road_width / 2 + 4 or map._trail_distances[i] < map.trail_width / 2 + 1:
		return false
	for tree in get_tree().get_nodes_in_group("Tree"):
		if pos.distance_to(Vector2(tree.position.x, tree.position.z)) < tree_room:
			return false
	return true

func is_near_garage(pos : Vector3) -> bool:
	return Vector2(pos.x, pos.z).distance_to(map._building_positions[0]) < garage_distance

func is_road(pos : Vector3) -> bool:
	return map._road_distances[map.get_index_near(Vector2(pos.x, pos.z))] < map.road_width / 2

func is_road_between(from : Vector3, to : Vector3) -> bool:
	for i in 11:
		if is_road(from.lerp(to, i / 10.0)):
			return true
	return false

# The direction from the closest road and into the forest
func get_way_from_road(pos : Vector3) -> Vector3:
	var flat_pos = Vector2(pos.x, pos.z)
	var closest = map._road_points[map.get_closest_point(map._road_points, flat_pos)]
	var way = closest.direction_to(flat_pos)
	return Vector3(way.x, 0, way.y)
