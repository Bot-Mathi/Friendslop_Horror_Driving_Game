extends Node3D

const CELL_SIZE = 2.0 # Meters between each point in the ground
const ROAD_COLUMNS = [-1, 0, 1] # Left, middle and right

@export var map_seed : int = 0 # 0 gives a new map each run. The same number always gives the same map
@export var map_width : float = 500.0
@export var map_length : float = 800.0

@export_group("Roads")
@export var road_width : float = 9.0
@export var road_rows : int = 7 # How many times the roads can split on the way to the end
@export var main_roads : int = 3 # These go all the way from the start to the end
@export var extra_roads : int = 8 # These are short cuts and dead ends
@export var road_height : float = 20.0 # The big, long hills. Both the roads and the forest follow them
@export var road_noise : FastNoiseLite
@export var rubble : MultiMeshInstance3D # Draws all the small stones along the road
@export var rubble_amount : int = 6 # Stones for each ground point at the edge of the road

@export_group("Trails")
@export var trail_count : int = 12
@export var trail_width : float = 4.0

@export_group("Forest")
@export var trees : Array[PackedScene]
@export var tree_spacing : int = 3 # How many cells each tree has for itself. Lower is more dense, but not below 2
@export var tree_view_distance : float = 150.0 # Trees further away are not drawn. The fog hides it
@export var bush : PackedScene
@export var bush_amount : float = 0.3 # 0 is no bushes, 1 is a bush next to every tree
@export var hill_height : float = 5.0
@export var hill_distance : float = 24.0 # How far from the road the hills have full height
@export var hill_noise : FastNoiseLite
@export var mud_amount : float = 0.4 # 0 is only grass, 1 is only mud
@export var mud_noise : FastNoiseLite

@export_group("Cliff")
@export var cliff_height : float = 55.0
@export var cliff_noise : FastNoiseLite

@export_group("Nodes")
@export var ground_material : Material
@export var car : Node3D
@export var player : Node3D

# The ground is a grid of points. These have one number for each point
var _points_x : int # How many points there are from left to right
var _points_z : int
var _heights : PackedFloat32Array
var _road_distances : PackedFloat32Array # How far it is to the middle of the nearest road
var _trail_distances : PackedFloat32Array # The same for the dirt trails
var _road_points : Array[Vector2] # Points along the middle of all the roads, 1 meter apart

# The places where roads can meet. The key is (column, row), and row 0 is the start
var _road_places = {}
var _road_angles = {}

func _ready():
	if map_seed == 0:
		map_seed = randi()
	seed(map_seed) # Everything random after this is the same for the same seed
	print("Map seed: ", map_seed)

	for noise in [road_noise, hill_noise, mud_noise, cliff_noise]:
		noise.seed = randi()

	_points_x = int(map_width / CELL_SIZE) + 1
	_points_z = int(map_length / CELL_SIZE) + 1

	make_roads()
	make_trails()
	make_heights()
	make_ground()
	place_rubble()
	plant_trees()
	plant_bushes()
	place_car_and_player()

# ---- Roads ----

func make_roads():
	_road_distances.resize(_points_x * _points_z)
	_road_distances.fill(hill_distance)

	for row in road_rows:
		for column in ROAD_COLUMNS:
			var z = lerp(0.4, -0.4, row / (road_rows - 1.0)) * map_length
			var x = column * map_width * 0.3 * cos(z / map_length * PI) # Narrow at the start and the end
			var random_offset = Vector2(randf_range(-20, 20), randf_range(-20, 20))
			_road_places[Vector2i(column, row)] = Vector2(x, z) + random_offset
			_road_angles[Vector2i(column, row)] = randf_range(-0.6, 0.6)
	_road_angles[Vector2i(0, 0)] = 0.0 # The car starts here, so the road has to be straight

	# The main roads pick a random way to the end, so they split up and meet again
	var places_with_road = []
	for i in main_roads:
		var place = Vector2i(0, 0)
		for row in range(1, road_rows):
			var next = Vector2i(clamp(place.x + randi_range(-1, 1), -1, 1), row)
			if row == road_rows - 1:
				next.x = 0
			add_road(place, next)
			places_with_road.append(next)
			place = next

	# The extra roads start from a place that already has a road, so everything is connected
	for i in extra_roads:
		var from = places_with_road.pick_random()
		var step = [Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(1, 0)].pick_random()
		if _road_places.has(from + step):
			add_road(from, from + step)
			places_with_road.append(from + step)

func add_road(from : Vector2i, to : Vector2i):
	var start = _road_places[from]
	var end = _road_places[to]

	# Roads leave a place either forwards or sideways. This makes them split and join smoothly
	var direction = Vector2(0, -1)
	if from.y == to.y:
		direction = Vector2(to.x - from.x, 0)
	var bend = direction * start.distance_to(end) * 0.4

	var curve = Curve2D.new()
	curve.bake_interval = 1.0
	curve.add_point(start, Vector2.ZERO, bend.rotated(_road_angles[from]))
	curve.add_point(end, -bend.rotated(_road_angles[to]))
	for road_point in curve.get_baked_points():
		_road_points.append(road_point)
		update_distances(_road_distances, road_point)

# Trails go from one random place on the roads to another, through the forest
func make_trails():
	_trail_distances.resize(_points_x * _points_z)
	_trail_distances.fill(hill_distance)

	var trails_made = 0
	for i in 1000: # Many of the random trails don't fit, so try a lot of times
		if trails_made == trail_count:
			break
		var start = _road_points.pick_random()
		var end = _road_points.pick_random()
		if start.distance_to(end) > 60 and start.distance_to(end) < 160 and is_trail_free(start, end):
			add_trail(start, end)
			trails_made += 1

# A trail needs forest all the way, so it doesn't follow a road or another trail
func is_trail_free(start : Vector2, end : Vector2) -> bool:
	for part in [0.25, 0.4, 0.5, 0.6, 0.75]:
		var i = get_index_near(start.lerp(end, part))
		if _road_distances[i] < 15 or _trail_distances[i] < 15:
			return false
	return true

func add_trail(start : Vector2, end : Vector2):
	var bend = (end - start) * 0.4
	var curve = Curve2D.new()
	curve.bake_interval = 1.0
	curve.add_point(start, Vector2.ZERO, bend.rotated(randf_range(-0.7, 0.7)))
	curve.add_point(end, -bend.rotated(randf_range(-0.7, 0.7)))
	for trail_point in curve.get_baked_points():
		update_distances(_trail_distances, trail_point)

# Tell all the ground points around a road or trail point how close it is
func update_distances(distances : PackedFloat32Array, point : Vector2):
	var center_x = int((point.x + map_width / 2) / CELL_SIZE)
	var center_z = int((point.y + map_length / 2) / CELL_SIZE)
	var reach = int(hill_distance / CELL_SIZE) + 1

	for z in range(max(center_z - reach, 0), min(center_z + reach + 1, _points_z)):
		for x in range(max(center_x - reach, 0), min(center_x + reach + 1, _points_x)):
			var i = get_index_at(x, z)
			distances[i] = min(distances[i], point.distance_to(get_ground_position(x, z)))

# ---- Ground ----

func get_index_at(x : int, z : int) -> int:
	return z * _points_x + x

# The index of the ground point closest to a position
func get_index_near(pos : Vector2) -> int:
	return get_index_at(roundi((pos.x + map_width / 2) / CELL_SIZE), roundi((pos.y + map_length / 2) / CELL_SIZE))

func get_ground_position(x : int, z : int) -> Vector2:
	return Vector2(x * CELL_SIZE - map_width / 2, z * CELL_SIZE - map_length / 2)

# False on the cliff and outside the map
func is_inside(pos : Vector2) -> bool:
	return abs(pos.x) < map_width / 2 - CELL_SIZE and abs(pos.y) < map_length / 2 - CELL_SIZE and get_cliff(pos) == 0

# The point on the ground at any position, also between the ground points
func get_ground_point(pos : Vector2) -> Vector3:
	var cell = (pos + Vector2(map_width, map_length) / 2) / CELL_SIZE
	var i = get_index_at(int(cell.x), int(cell.y))
	var part = cell - cell.floor()
	var back = lerp(_heights[i], _heights[i + 1], part.x)
	var front = lerp(_heights[i + _points_x], _heights[i + _points_x + 1], part.x)
	return Vector3(pos.x, lerp(back, front, part.y), pos.y)

# For placing things so they stand on the ground, and lean with the slope
func get_ground_transform(pos : Vector2, angle : float) -> Transform3D:
	var cell = (pos + Vector2(map_width, map_length) / 2) / CELL_SIZE
	var normal = get_normal(roundi(cell.x), roundi(cell.y))
	var lean = Basis(Quaternion(Vector3.UP, normal))
	return Transform3D(lean * Basis(Vector3.UP, angle), get_ground_point(pos))

# 0 is inside the playing area, 1 is on top of the cliff
func get_cliff(pos : Vector2) -> float:
	# The playing area is an oval. This is 0 in the middle of the map, and 1 at the edge
	var edge = Vector2(pos.x / map_width * 2, pos.y / map_length * 2).length()
	edge += cliff_noise.get_noise_2dv(pos) * 0.1 # Makes the cliff zig-zag
	return smoothstep(0.91, 0.94, edge)

func make_heights():
	_heights.resize(_points_x * _points_z)
	for z in _points_z:
		for x in _points_x:
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			# The road only has soft slopes. The hills get higher when you get away from the road
			var hill_amount = smoothstep(road_width / 2 + 1, hill_distance, _road_distances[i])
			_heights[i] = road_noise.get_noise_2dv(pos) * road_height
			_heights[i] += hill_noise.get_noise_2dv(pos) * hill_height * hill_amount
			_heights[i] += get_cliff(pos) * cliff_height * hill_amount

func make_ground():
	var vertices : PackedVector3Array
	var normals : PackedVector3Array
	var uvs : PackedVector2Array # The shader uses these to choose the color. x is the road distance, y is the mud
	var trail_uvs : PackedVector2Array # x is the trail distance

	for z in _points_z:
		for x in _points_x:
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			vertices.append(Vector3(pos.x, _heights[i], pos.y))
			normals.append(get_normal(x, z))
			uvs.append(Vector2(_road_distances[i] - road_width / 2, get_mud(pos)))
			trail_uvs.append(Vector2(_trail_distances[i] - trail_width / 2, 0))

	# Every triangle goes to one of the ground types, so the wheels know what they drive on
	var triangles = {"Road": PackedInt32Array(), "Dirt": PackedInt32Array(), "Grass": PackedInt32Array()}
	for z in _points_z - 1:
		for x in _points_x - 1:
			var i = get_index_at(x, z)
			var below = i + _points_x
			for triangle in [[i, i + 1, below], [i + 1, below + 1, below]]:
				var middle = (uvs[triangle[0]] + uvs[triangle[1]] + uvs[triangle[2]]) / 3
				var trail_middle = (trail_uvs[triangle[0]] + trail_uvs[triangle[1]] + trail_uvs[triangle[2]]) / 3
				var type = "Grass"
				if middle.x < 0:
					type = "Road"
				elif middle.y > 0 or trail_middle.x < 0:
					type = "Dirt"
				triangles[type].append_array(triangle)

	for type in triangles:
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = trail_uvs
		arrays[Mesh.ARRAY_INDEX] = triangles[type]

		var ground = MeshInstance3D.new()
		ground.name = type
		ground.mesh = ArrayMesh.new()
		ground.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		ground.material_override = ground_material
		add_child(ground)
		ground.create_trimesh_collision() # Adds a StaticBody3D as a child
		ground.get_child(0).add_to_group(type)

func get_normal(x : int, z : int) -> Vector3:
	var left = _heights[get_index_at(max(x - 1, 0), z)]
	var right = _heights[get_index_at(min(x + 1, _points_x - 1), z)]
	var back = _heights[get_index_at(x, max(z - 1, 0))]
	var front = _heights[get_index_at(x, min(z + 1, _points_z - 1))]
	return Vector3(left - right, CELL_SIZE * 2, back - front).normalized()

# More than 0 is mud, less than 0 is grass
func get_mud(pos : Vector2) -> float:
	return (mud_noise.get_noise_2dv(pos) + 1) / 2 - (1 - mud_amount)

# ---- Rubble, trees, car and player ----

# Small stones along the edge of the road. They have no collision, so the car just drives over them
func place_rubble():
	var stones = []
	for z in _points_z:
		for x in _points_x:
			var i = get_index_at(x, z)
			if abs(_road_distances[i] - road_width / 2) > 1.2:
				continue
			for stone in rubble_amount:
				var offset = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
				var normal = get_normal(x, z)
				offset.y = -(normal.x * offset.x + normal.z * offset.z) / normal.y # Follow the slope

				var pos = get_ground_position(x, z)
				var size = Vector3(randf_range(0.5, 1.5), randf_range(0.3, 0.8), randf_range(0.5, 1.5)) * randf_range(0.5, 1.5)
				var stone_basis = Basis(Vector3.UP, randf_range(0, TAU)).scaled_local(size)
				stones.append(Transform3D(stone_basis, Vector3(pos.x, _heights[i], pos.y) + offset))

	rubble.multimesh.instance_count = stones.size()
	for i in stones.size():
		rubble.multimesh.set_instance_transform(i, stones[i])

func plant_trees():
	# Each tree gets its own square of cells. It never stands in the last cell,
	# so there is always some space between two trees
	for square_z in range(0, _points_z - tree_spacing, tree_spacing):
		for square_x in range(0, _points_x - tree_spacing, tree_spacing):
			var x = square_x + randi_range(0, tree_spacing - 2)
			var z = square_z + randi_range(0, tree_spacing - 2)
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			if _road_distances[i] < road_width / 2 + 3 or _trail_distances[i] < trail_width / 2 + 1.5:
				continue
			if get_cliff(pos) > 0:
				continue

			var tree = trees.pick_random().instantiate()
			tree.position = Vector3(pos.x, _heights[i], pos.y)
			tree.rotation.y = randf_range(0, TAU)
			tree.scale = Vector3.ONE * randf_range(0.8, 1.2)
			tree.get_child(0).visibility_range_end = tree_view_distance
			tree.add_to_group("Tree") # Leaves fall from everything in this group
			add_child(tree)

func plant_bushes():
	# The bushes stand in the last cell of each square, where there never is a tree
	for z in range(tree_spacing - 1, _points_z, tree_spacing):
		for x in range(tree_spacing - 1, _points_x, tree_spacing):
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			if randf() > bush_amount or get_cliff(pos) > 0:
				continue
			if _road_distances[i] < road_width / 2 + 2 or _trail_distances[i] < trail_width / 2:
				continue

			var new_bush = bush.instantiate()
			new_bush.position = Vector3(pos.x, _heights[i], pos.y)
			new_bush.rotation.y = randf_range(0, TAU)
			new_bush.scale = Vector3.ONE * randf_range(0.8, 1.3)
			new_bush.view_distance = tree_view_distance
			add_child(new_bush)

func place_car_and_player():
	var start = _road_places[Vector2i(0, 0)]
	var height = road_noise.get_noise_2dv(start) * road_height
	car.global_position = Vector3(start.x, height + 0.5, start.y)
	player.global_position = car.global_position + Vector3(-3, 1, 0)
