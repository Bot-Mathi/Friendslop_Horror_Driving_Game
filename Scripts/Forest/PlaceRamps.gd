extends Node3D

# Places the ramps when the map is done. They stand in the side of the road, and point the same way as the road.
# The road gets wider before each ramp, and you land on the road or right next to it. The trees that are in the way are deleted.
# This node has to be below the Map node, and above everything that is placed in the forest

@export var map : Node3D
@export var ramps : Array[PackedScene] # Each ramp is a random one of these
@export_range(0, 12) var ramp_count : int = 4 # There can be fewer, if the roads have no room for all of them
@export var road_distance : float = 3.0 # From the edge of the road to the middle of the ramp
@export var asphalt_length : int = 30 # Meters where the road gets wider before the ramp
@export var asphalt_width : float = 6.0 # How much wider it gets
@export var ramp_length : int = 7 # How long the model of the ramp is
@export var landing_length : int = 50 # There are no trees this many meters after the ramp
@export var room : float = 7.0 # And this many meters to each side
@export var max_turn : float = 10.0 # How many degrees the road can turn before the ramp
@export var landing_distance : float = 12.0 # You never land further away from the middle of the road than this
@export var ramp_distance : float = 70.0 # Meters between two ramps
@export var start_distance : float = 50.0 # Meters from where the players start

func _ready():
	for i in 3000: # Many of the random places don't fit, so try a lot of times
		if get_child_count() == ramp_count * 2: # A ramp and its asphalt
			break
		var road = map.road_lines.pick_random()
		if randf() < 0.5: # Some of the ramps are for the cars that drive the other way
			road = map.get_reversed(road)
		var last_point = road.size() - 1 - ramp_length - landing_length
		if last_point <= asphalt_length:
			continue # The road is too short
		var point = randi_range(asphalt_length + 1, last_point)
		if is_free(road, point):
			place_ramp(road, point)

# The position to the right of a road point. The distance is measured from the edge of the road
func get_side(road : PackedVector2Array, point : int, distance : float) -> Vector2:
	var direction = road[point - 1].direction_to(road[point])
	return road[point] - direction.orthogonal() * (map.road_width / 2 + distance)

# The road can't turn away from the ramp before you have landed. There can't be a building, a car, the cliff or another ramp in the way
func is_free(road : PackedVector2Array, point : int) -> bool:
	var foot = get_side(road, point, road_distance)
	var direction = road[point - 1].direction_to(road[point])
	var to_side = direction.orthogonal() * room
	var start = get_side(road, point - asphalt_length, road_distance)
	var end = foot + direction * (ramp_length + landing_length)
	if abs(direction.angle_to(start.direction_to(foot))) > deg_to_rad(max_turn):
		return false
	for meter in range(-asphalt_length, ramp_length + landing_length + 1, 3):
		var pos = foot + direction * meter
		if not map.is_inside(pos + to_side) or not map.is_inside(pos - to_side):
			return false
		var distance = map._road_distances[map.get_index_near(pos)]
		if distance > landing_distance:
			return false
		if meter in range(ramp_length) and distance < map.road_width / 2 + road_distance - 1.5: # The ramp can't stand out on the road
			return false
		for building in map._building_positions.size():
			if map.get_distance_to_building(building, pos) < 15:
				return false
	for other in get_children():
		if foot.distance_to(Vector2(other.position.x, other.position.z)) < ramp_distance:
			return false
	if get_distance(map._road_points[map._start_point], start, end) < start_distance:
		return false
	for car in get_tree().get_nodes_in_group("Car"):
		if get_distance(Vector2(car.global_position.x, car.global_position.z), start, end) < room + 3:
			return false
	# The ramp can't lean much to the side, because then you land in the trees
	if abs(get_height(foot + to_side / 2) - get_height(foot - to_side / 2)) > 0.7:
		return false
	# You land downhill. If you drive up a hill, the ramp doesn't make you fly
	var middle = foot + direction * (ramp_length + 15)
	return get_height(middle) < get_height(foot) and get_height(end) < get_height(foot)

# How far it is from a position to the line between the start and the end
func get_distance(pos : Vector2, start : Vector2, end : Vector2) -> float:
	return pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, start, end))

func get_height(pos : Vector2) -> float:
	return map.get_ground_point(pos).y

func place_ramp(road : PackedVector2Array, point : int):
	var foot = get_side(road, point, road_distance)
	var direction = road[point - 1].direction_to(road[point])
	var ramp_end = foot + direction * ramp_length
	map.clear_ground(get_side(road, point - asphalt_length, road_distance), foot, room)
	map.clear_ground(foot, ramp_end + direction * landing_length, room)
	add_child(make_asphalt(road, point))

	# It leans with the slope
	var place = map.get_ground_transform(foot, 0)
	var new_ramp = ramps.pick_random().instantiate()
	new_ramp.transform = Transform3D(Basis.looking_at(map.get_ground_point(ramp_end) - place.origin, place.basis.y), place.origin)
	new_ramp.add_to_group("Ramp") # So Recorder.gd can see when someone flies over it
	add_child(new_ramp)

# The extra asphalt before the ramp. It lies a bit above the ground, so the grass doesn't come through.
# The material is the same as on the ground, so it looks like a part of the road
func make_asphalt(road : PackedVector2Array, point : int) -> StaticBody3D:
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points_in_row = 6 # From the road and out to the side
	for meter in asphalt_length + 2: # The last meter is under the ramp
		var width = asphalt_width * smoothstep(0, asphalt_length / 2.0, meter) # It has full width halfway to the ramp
		for i in points_in_row:
			var distance = lerp(-1.5, width + 0.6, i / (points_in_row - 1.0)) # It starts inside the road, and ends with a bit of gravel
			var pos = get_side(road, point - asphalt_length + meter, distance)
			surface.set_uv(Vector2(distance - width, map.get_mud(pos)))
			surface.set_uv2(Vector2.ONE * 20) # No trail and no building here
			surface.add_vertex(map.get_ground_point(pos) + Vector3.UP * lerp(0.02, 0.06, min(meter / 10.0, 1.0))) # Almost no edge where it starts
	for meter in asphalt_length + 1:
		for i in points_in_row - 1:
			var corner = meter * points_in_row + i
			var next = corner + points_in_row # The same point in the next row
			for index in [corner, next, corner + 1, next, next + 1, corner + 1]:
				surface.add_index(index)
	surface.generate_normals()

	var asphalt = StaticBody3D.new()
	asphalt.add_to_group("Road") # So the wheels know what they drive on
	var model = MeshInstance3D.new()
	model.mesh = surface.commit()
	model.material_override = map.ground_material
	model.set_layer_mask_value(3, true) # So it is on the minimap, like the roads
	asphalt.add_child(model)
	var shape = CollisionShape3D.new()
	shape.shape = model.mesh.create_trimesh_shape()
	asphalt.add_child(shape)
	return asphalt
