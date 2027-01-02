extends Node3D

# This node has to be below the Map node, so the roads are ready before the streetlights
@export var map : Node3D
@export var streetlights : Array[PackedScene]
@export var distance_between : int = 45
@export var distance_to_road : float = 1.2
@export var meters_of_same_type : int = 180 # Then it changes to the next type of streetlight

func _ready():
	var side = 1
	for i in range(10, map._road_points.size() - 1, distance_between): # The road points are 1 meter apart
		var type = streetlights[i / meters_of_same_type % streetlights.size()]
		place_streetlight(type, map._road_points[i], map._road_points[i + 1], side)
		side = -side # Every second streetlight is on the other side of the road

func place_streetlight(type : PackedScene, road_point : Vector2, next_point : Vector2, side : int):
	var to_side = road_point.direction_to(next_point).orthogonal() * side
	var pos = road_point + to_side * (map.road_width / 2 + distance_to_road)
	var i = map.get_index_near(pos)

	# Don't stand on another road, on a trail, or right next to another streetlight
	for other_point in map._road_points:
		if pos.distance_to(other_point) < map.road_width / 2 + 0.8:
			return
	if map._trail_distances[i] < map.trail_width / 2 + 1:
		return
	for other in get_children():
		if pos.distance_to(Vector2(other.position.x, other.position.z)) < distance_between / 2.0:
			return

	var streetlight = type.instantiate()
	streetlight.name = "Streetlight" + str(get_child_count() + 1) # It has to have the same name for everyone
	streetlight.position = Vector3(pos.x, map._heights[i], pos.y)
	streetlight.rotation.y = to_side.angle_to(Vector2.LEFT) # Point the lamp at the road
	add_child(streetlight)
