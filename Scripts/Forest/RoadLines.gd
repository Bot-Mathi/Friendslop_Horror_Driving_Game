extends MultiMeshInstance3D

# Paints worn white lines in the middle of the roads. This node has to be below the Map node
@export var map : Node3D
@export var distance_between : int = 7
@export var missing_lines : float = 0.25 # Some of the lines are worn away. 0 is none, 1 is all

func _ready():
	var lines = []
	for i in range(3, map._road_points.size() - 1, distance_between): # The road points are 1 meter apart
		var pos = map._road_points[i]
		var direction = pos.direction_to(map._road_points[i + 1])
		if direction == Vector2.ZERO or randf() < missing_lines or is_crossing(pos, direction):
			continue

		var start = map.get_ground_point(pos - direction)
		var end = map.get_ground_point(pos + direction)
		lines.append(Transform3D(Basis.looking_at(end - start), (start + end) / 2 + Vector3.UP * 0.02))

	multimesh.instance_count = lines.size()
	for i in lines.size():
		multimesh.set_instance_transform(i, lines[i])

# There are no lines where two roads meet
func is_crossing(pos : Vector2, direction : Vector2) -> bool:
	for other in map._road_points:
		# A point on the same road is in front or behind, but never to the side
		if pos.distance_to(other) < 7 and abs(direction.cross(other - pos)) > 1.2:
			return true
	return false
