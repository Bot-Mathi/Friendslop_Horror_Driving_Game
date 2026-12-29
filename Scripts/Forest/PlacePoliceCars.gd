extends "res://Scripts/Forest/PlaceMonsters.gd"

# The police cars begin in the middle of a random road

func get_random_place() -> Vector2:
	return map._road_points[map._road_middles.pick_random()]

# There can't be another car in the way
func is_free(pos : Vector2) -> bool:
	for car in get_tree().get_nodes_in_group("Car"):
		if pos.distance_to(Vector2(car.global_position.x, car.global_position.z)) < 10:
			return false
	return super(pos)

# In the right side of the road, and turned the same way as the road
func get_transform_at(pos : Vector2) -> Transform3D:
	var i = map.get_closest_point(map._road_points, pos)
	var back = map.get_ground_point(map.get_road_side(i - 1, -1, -2.0))
	var front = map.get_ground_point(map.get_road_side(i + 1, -1, -2.0))
	return Transform3D(Basis.looking_at(front - back), (back + front) / 2 + Vector3.UP * 0.5)
