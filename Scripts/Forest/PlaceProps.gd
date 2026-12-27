extends Node3D

# Places fences, road signs, logs and stumps. This node has to be below the Map and Streetlights nodes
@export var map : Node3D
@export var streetlights : Node3D

@export_group("Fences")
@export var fence : PackedScene
@export var fence_count : int = 22
@export var fence_length : int = 8 # How many pieces each fence has. A piece is 3 meters
@export var fence_distance : float = 2.2 # From the edge of the road

@export_group("Signs")
@export var signs : Array[PackedScene]
@export var distance_between_signs : int = 110
@export var sign_distance : float = 1.6 # From the edge of the road

@export_group("Forest floor")
@export var logs : Array[PackedScene]
@export var log_count : int = 250 # Many of them have no room between the trees, so there will be fewer

func _ready():
	place_fences()
	place_signs()
	place_logs()

func place_fences():
	for i in fence_count:
		var side = [-1, 1].pick_random()
		var first_point = randi_range(0, map._road_points.size() - 1)
		for piece in fence_length:
			var start = get_road_side(first_point + piece * 3, side, fence_distance)
			var end = get_road_side(first_point + piece * 3 + 3, side, fence_distance)
			# If it jumps far, the next point is on another road
			if start.distance_to(end) > 5 or not is_free((start + end) / 2, 2.0):
				continue

			var new_fence = fence.instantiate()
			var start_3d = map.get_ground_point(start)
			var end_3d = map.get_ground_point(end)
			new_fence.position = (start_3d + end_3d) / 2
			new_fence.basis = Basis.looking_at(end_3d - start_3d) * Basis(Vector3.UP, PI / 2) # The model is long along x, not z
			add_child(new_fence)

func place_signs():
	for i in range(distance_between_signs / 2, map._road_points.size(), distance_between_signs):
		var pos = get_road_side(i, -1, sign_distance)
		if not is_free(pos, 3.0):
			continue
		var new_sign = signs.pick_random().instantiate()
		new_sign.position = map.get_ground_point(pos)
		var to_start = map._road_points[i].direction_to(map._road_points[i - 1])
		new_sign.rotation.y = to_start.angle_to(Vector2.DOWN) # Faces the cars coming from the start
		add_child(new_sign)

func place_logs():
	for i in log_count:
		var pos = Vector2(randf_range(-0.5, 0.5) * map.map_width, randf_range(-0.5, 0.5) * map.map_length)
		if not map.is_inside(pos) or map._road_distances[map.get_index_near(pos)] < map.road_width / 2 + 6:
			continue
		if not is_free(pos, 2.2):
			continue
		var new_log = logs.pick_random().instantiate()
		new_log.transform = map.get_ground_transform(pos, randf_range(0, TAU))
		add_child(new_log)

# A position next to the road. side is -1 for the right side, and 1 for the left side
func get_road_side(i : int, side : int, distance : float) -> Vector2:
	i = clamp(i, 0, map._road_points.size() - 2)
	var direction = map._road_points[i].direction_to(map._road_points[i + 1])
	return map._road_points[i] + direction.orthogonal() * side * (map.road_width / 2 + distance)

# Is there room for something here, without standing on a road, a trail or something else
func is_free(pos : Vector2, room : float) -> bool:
	if map._trail_distances[map.get_index_near(pos)] < map.trail_width / 2 + room:
		return false
	for road_point in map._road_points:
		if pos.distance_to(road_point) < map.road_width / 2 + 1:
			return false
	for other in get_tree().get_nodes_in_group("Tree") + streetlights.get_children() + get_children():
		if pos.distance_to(Vector2(other.position.x, other.position.z)) < room:
			return false
	return true
