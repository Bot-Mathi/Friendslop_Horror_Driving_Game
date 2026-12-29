extends "res://Scripts/Forest/PlaceMonsters.gd"

# The Thin Ones begin between the trees. They also ask this node where the forest, the garage and the closest road are.
# They never go closer to Don's garage than garage_distance, and don't hunt you there

@export var tree_room : float = 1.5 # Meters to the nearest tree

# Is this a place in the forest where he can stand?
func is_free(pos : Vector2) -> bool:
	if not super(pos):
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

# Meters to the middle of the closest road
func get_road_distance(pos : Vector2) -> float:
	var distance = INF
	for i in range(0, map._road_points.size(), 10): # They are 1 meter apart, so every tenth point is enough
		distance = min(distance, pos.distance_to(map._road_points[i]))
	return distance

# The direction from the closest road and into the forest
func get_way_from_road(pos : Vector3) -> Vector3:
	var flat_pos = Vector2(pos.x, pos.z)
	var closest = map._road_points[map.get_closest_point(map._road_points, flat_pos)]
	var way = closest.direction_to(flat_pos)
	return Vector3(way.x, 0, way.y)
