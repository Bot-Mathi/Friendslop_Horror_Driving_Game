extends "res://Scripts/Forest/PlaceMonsters.gd"

# The dolls begin at the edge of random roads

const Doll = preload("res://Scripts/Monsters/Doll.gd")

@export var distance_to_road : float = 0.7 # Meters from the edge of the road

func get_random_place() -> Vector2:
	return map.get_road_side(randi() % map._road_points.size(), [-1, 1].pick_random(), distance_to_road)

func is_free(pos : Vector2) -> bool:
	return super(pos) and map._road_distances[map.get_index_near(pos)] > map.road_width / 2 # Not out on another road

func get_transform_at(pos : Vector2) -> Transform3D:
	return super(pos).translated(Vector3.UP * Doll.HALF_HEIGHT)
