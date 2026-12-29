extends Node3D

const VehicleChoices = preload("res://Scripts/Multiplayer/VehicleChoices.gd")

const CELL_SIZE = 2.0 # Meters between each point in the ground
const SQUARE_CELLS = 20 # The ground and the rubble are split into squares this wide, so only the ones the camera sees are drawn
const PARKING_LENGTH = 7.0 # Meters each parked car has for itself
const BUILDING_ROOM = 13.0 # How far there is empty, flat ground to all sides of the middle of a gas station
const BUILDING_SLOPE = 80.0 # Outside the flat ground, it takes this many meters to get back to the normal height
const YARD_SIZE = Vector2(48, 40) # The flat ground at Don's Place, with 2 meters outside the fence. x is along the road
const YARD_ROOM = 23.0 # From the edge of the road to the middle of the yard
const JUMP_ASPHALT = 30.0 # Meters of asphalt from the road to the ramp
const JUMP_ANGLE = 0.35 # How much the asphalt turns away from the road. 0.35 is 20 degrees
const RAMP_LENGTH = 7.0 # How long the model of the ramp is
const LANDING_LENGTH = 50.0 # Nothing stands in the way this many meters after the ramp
const LANDING_WIDTH = 6.0 # The dirt gets a bit wider than this, and the trees stand outside it

@export var map_seed : int = 0 # 0 uses the random number from the host. The same number always gives the same map
@export_range(400, 1000) var map_width : float = 500.0
@export_range(400, 1000) var map_length : float = 800.0

@export_group("Roads")
@export_range(5, 12) var road_width : float = 9.0
@export_range(90, 150) var road_spacing : float = 120.0 # Meters between the places where roads meet. Lower gives more and shorter roads
@export_range(0, 1) var road_loops : float = 0.5 # 0 gives many dead ends, 1 gives many ways to drive around in circles
@export_range(1, 8) var parking_spots : int = 8 # The road has room for this many cars in a row where the players start
@export var road_height : float = 20.0 # The big, long hills. Both the roads and the forest follow them
@export var road_noise : FastNoiseLite
@export var rubble : MultiMeshInstance3D # Draws all the small stones along the road
@export_range(0, 12) var rubble_amount : int = 6 # Stones for each ground point at the edge of the road

@export_group("Trails")
@export_range(0, 40) var trail_count : int = 12
@export_range(2, 8) var trail_width : float = 4.0

@export_group("Jumps")
@export var ramp : PackedScene
@export_range(0, 12) var jump_count : int = 4 # There can be fewer, if the forest has no room for all of them

@export_group("Buildings")
@export var garage : Node3D # Don's Place, with the garage, the shop and the fence around it
@export var gas_stations : Array[PackedScene] # Each gas station is a random one of these
@export_range(1, 8) var gas_station_count : int = 3 # There can be fewer, if the map is too small for all of them
@export_range(0, 6) var parts_per_station : int = 4 # Random car parts that lie at each gas station

@export_group("Cars to find")
@export var parked_vehicles : Array[PackedScene] # They take turns, so there is always a mix of them
@export_range(0, 20) var parked_car_count : int = 8 # Empty cars and Vespas anywhere on the map, also in the middle of the forest
@export var missing_parts : Array[float] = [0.0, 0.2, 0.5, 0.8] # Each car gets a random one of these. 0 is not missing anything, and 1 is missing everything
@export_range(0, 1) var dead_battery_chance : float = 0.3 # How many of them need a jump start. 0.3 is 3 out of 10

@export_group("Forest")
@export var trees : Array[PackedScene]
@export_range(2, 10) var tree_spacing : int = 3 # How many cells each tree has for itself. Lower is more dense
@export var tree_view_distance : float = 150.0 # Trees further away are not drawn. The fog hides it
@export var bush : PackedScene
@export_range(0, 1) var bush_amount : float = 0.3 # 0 is no bushes, 1 is a bush next to every tree
@export var hill_height : float = 5.0
@export_range(15, 40) var hill_distance : float = 24.0 # How far from the road the hills have full height
@export var hill_noise : FastNoiseLite
@export_range(0, 1) var mud_amount : float = 0.4 # 0 is only grass, 1 is only mud
@export var mud_noise : FastNoiseLite

@export_group("Cliff")
@export var cliff_height : float = 55.0
@export var cliff_noise : FastNoiseLite

@export_group("Nodes")
@export var ground_material : Material

# The ground is a grid of points. These have one number for each point
var _points_x : int # How many points there are from left to right
var _points_z : int
var _heights : PackedFloat32Array
var _road_distances : PackedFloat32Array # How far it is to the middle of the nearest road
var _trail_distances : PackedFloat32Array # The same for the dirt trails
var _jump_distances : PackedFloat32Array # The same for the jumps, all the way from the road to the end of the landing
var _road_points : Array[Vector2] # Points along the middle of all the roads, 1 meter apart

# The places where roads meet. They have no order, so no place is the start or the end
var _road_places : Array[Vector2]
var _connections = {} # For each place, all the places it has a road to
var _roads = [] # The two places each road goes between
var road_lines : Array[PackedVector2Array] # The points along each road. The police car drives along these
var _road_middles : Array[int] # Where the middle of each road is in _road_points

# The start and the buildings are next to the middle of a road. The side is 1 or -1, like in get_road_side
var _start_point : int
var _start_side : int
var _building_points : Array[int] # The first one is Don's Place, and the rest are gas stations
var _building_positions : Array[Vector2]
var _jumps = [] # Where each jump leaves the road, and the direction it goes in
var _parked_cars = [] # The position and the angle of each parked car

func _ready():
	if map_seed == 0:
		map_seed = Network.map_seed
	seed(map_seed) # Everything random after this is the same for the same seed
	print("Map seed: ", map_seed)

	for noise in [road_noise, hill_noise, mud_noise, cliff_noise]:
		noise.seed = randi()

	_points_x = int(map_width / CELL_SIZE) + 1
	_points_z = int(map_length / CELL_SIZE) + 1

	make_road_places()
	make_roads()
	choose_start()
	choose_building_places()
	choose_jumps()
	make_trails()
	choose_car_places()
	make_heights()
	make_ground()
	place_rubble()
	place_ramps()
	plant_trees()
	plant_bushes()
	place_player_vehicles()
	place_buildings()
	place_parked_cars()
	place_station_parts()

# ---- Roads ----

# Find random places all over the map, that are not too close to the cliff or to each other
func make_road_places():
	for i in 3000: # Many of the random places don't fit, so try a lot of times
		var place = Vector2(randf_range(-0.5, 0.5) * map_width, randf_range(-0.5, 0.5) * map_length)
		if get_edge(place) < 0.75 and is_place_free(place):
			_road_places.append(place)
			_connections[place] = []

func is_place_free(place : Vector2) -> bool:
	for other in _road_places:
		if place.distance_to(other) < road_spacing:
			return false
	return true

func make_roads():
	_road_distances.resize(_points_x * _points_z)
	_road_distances.fill(hill_distance)

	# A new road always starts from a place that already has a road, so everything is connected
	var pairs = get_neighbor_pairs()
	var connected_places = [_road_places[0]]
	for i in 3000:
		var pair = pairs.pick_random()
		if (pair[0] in connected_places) != (pair[1] in connected_places) and is_road_free(pair[0], pair[1]):
			connect_places(pair[0], pair[1])
			connected_places.append(pair[1] if pair[0] in connected_places else pair[0])

	# Now there is only one way to get everywhere. These roads make it possible to drive in circles
	for pair in pairs:
		if randf() < road_loops and pair[0] in connected_places and pair[1] in connected_places and is_road_free(pair[0], pair[1]):
			connect_places(pair[0], pair[1])

	for road in _roads:
		add_road(road[0], road[1])

# Splits the map into triangles with a place in each corner. Roads along the sides of them never cross each other
func get_neighbor_pairs() -> Array:
	var pairs = []
	var corners = Geometry2D.triangulate_delaunay(_road_places)
	for i in range(0, corners.size(), 3):
		for side in [[0, 1], [1, 2], [2, 0]]:
			var from = _road_places[corners[i + side[0]]]
			var to = _road_places[corners[i + side[1]]]
			if not [from, to] in pairs and not [to, from] in pairs:
				pairs.append([from, to])
	return pairs

func connect_places(from : Vector2, to : Vector2):
	_connections[from].append(to)
	_connections[to].append(from)
	_roads.append([from, to])

# Two roads from the same place have to go in different directions, so they never lie on top of each other
func is_road_free(from : Vector2, to : Vector2) -> bool:
	for other in _connections[from]:
		if abs((to - from).angle_to(other - from)) < 0.8:
			return false
	for other in _connections[to]:
		if abs((from - to).angle_to(other - to)) < 0.8:
			return false
	return true

func add_road(from : Vector2, to : Vector2):
	var bend = from.distance_to(to) * 0.4
	var curve = Curve2D.new()
	curve.bake_interval = 1.0
	curve.add_point(from, Vector2.ZERO, get_road_direction(from, to) * bend)
	curve.add_point(to, get_road_direction(to, from) * bend)

	var points = curve.get_baked_points()
	road_lines.append(points)
	_road_middles.append(_road_points.size() + points.size() / 2)
	for road_point in points:
		_road_points.append(road_point)
		update_distances(_road_distances, road_point)

# The direction a road leaves a place in
func get_road_direction(from : Vector2, to : Vector2) -> Vector2:
	# If there only is one other road here, the two roads become one long, smooth road
	for other in _connections[from]:
		if other != to and _connections[from].size() == 2:
			return other.direction_to(to)
	return from.direction_to(to).rotated(randf_range(-0.2, 0.2))

# A position next to the road. side is -1 for the right side, and 1 for the left side
func get_road_side(i : int, side : int, distance : float) -> Vector2:
	i = clamp(i, 0, _road_points.size() - 2)
	var direction = _road_points[i].direction_to(_road_points[i + 1])
	return _road_points[i] + direction.orthogonal() * side * (road_width / 2 + distance)

# The number of the point on a road that is closest to a position
func get_closest_point(road : PackedVector2Array, pos : Vector2) -> int:
	var closest = 0
	for i in road.size():
		if pos.distance_to(road[i]) < pos.distance_to(road[closest]):
			closest = i
	return closest

func get_closest_road(roads : Array[PackedVector2Array], pos : Vector2) -> PackedVector2Array:
	var closest_road = roads[0]
	var closest_distance = INF
	for road in roads:
		var distance = pos.distance_to(road[get_closest_point(road, pos)])
		if distance < closest_distance:
			closest_distance = distance
			closest_road = road
	return closest_road

# All the roads that start where this one ends. At a dead end it is the same road, but back again
func get_next_roads(road : PackedVector2Array) -> Array[PackedVector2Array]:
	var next_roads : Array[PackedVector2Array] = []
	for other in road_lines:
		if other[0] == road[-1] and other[-1] != road[0]:
			next_roads.append(other)
		elif other[-1] == road[-1] and other[0] != road[0]:
			next_roads.append(get_reversed(other))
	if next_roads.is_empty():
		next_roads.append(get_reversed(road))
	return next_roads

func get_reversed(road : PackedVector2Array) -> PackedVector2Array:
	var reversed_road = road.duplicate()
	reversed_road.reverse()
	return reversed_road

# The side of the road that is closest to the middle of the map, so there is no cliff
func get_inner_side(i : int) -> int:
	return 1 if get_road_side(i, 1, 0).length() < get_road_side(i, -1, 0).length() else -1

# The players start at a random road. The ground there counts as a trail,
# so it becomes dirt, and nothing else is placed on it
func choose_start():
	_trail_distances.resize(_points_x * _points_z)
	_trail_distances.fill(hill_distance)

	_start_point = _road_middles.pick_random()
	_start_side = get_inner_side(_start_point)
	var row_length = int(parking_spots * PARKING_LENGTH)
	for i in range(-row_length / 2, row_length / 2):
		update_distances(_trail_distances, get_road_side(_start_point + i, _start_side, 2.0))

func choose_building_places():
	# Don's Place needs a lot of room, so it can be anywhere along the roads where it fits. It is far away from the start
	var places : Array[int] = []
	for point in range(0, _road_points.size(), 5):
		if is_yard_free(point):
			places.append(point)
	sort_by_space(places, YARD_ROOM)
	add_building(places.slice(places.size() / 2).pick_random(), YARD_ROOM)

	# Each gas station takes the road that is furthest away from the start and all the other buildings
	for i in gas_station_count:
		sort_by_space(_road_middles)
		if i > 0 and get_space(_road_middles.back()) < BUILDING_ROOM + BUILDING_SLOPE:
			break # No more room. The hills around two buildings would mix. There is always one, because the key to Don's Place is there
		add_building(_road_middles.back())

func add_building(point : int, room : float = BUILDING_ROOM):
	_building_points.append(point)
	_building_positions.append(get_building_position(point, room))
	for z in _points_z: # The ground around it counts as a trail, like at the start
		for x in _points_x:
			var i = get_index_at(x, z)
			var distance = get_distance_to_building(_building_points.size() - 1, get_ground_position(x, z))
			_trail_distances[i] = min(_trail_distances[i], distance)

func get_building_position(point : int, room : float = BUILDING_ROOM) -> Vector2:
	return get_road_side(point, get_inner_side(point), room)

# How far it is to the flat ground around a building. It is round at the gas stations, and a rectangle at Don's Place
func get_distance_to_building(number : int, pos : Vector2) -> float:
	var building = _building_positions[number]
	if number > 0:
		return max(pos.distance_to(building) - BUILDING_ROOM, 0)
	var to_road = building.direction_to(_road_points[_building_points[0]])
	var way = pos - building
	var outside = Vector2(abs(way.cross(to_road)), abs(way.dot(to_road))) - YARD_SIZE / 2
	return outside.max(Vector2.ZERO).length()

func is_on_road(pos : Vector2) -> bool:
	return is_inside(pos) and _road_distances[get_index_near(pos)] < road_width / 2

# Inside Don's fence, or right outside it. The monsters can't hurt you there
func is_at_garage(pos : Vector3) -> bool:
	return get_distance_to_building(0, Vector2(pos.x, pos.z)) == 0

# Is there room for all of Don's Place here, without another road, the start or the cliff in the way?
func is_yard_free(point : int) -> bool:
	var middle = get_building_position(point, YARD_ROOM)
	var to_road = middle.direction_to(_road_points[point])
	for x in range(-YARD_SIZE.x / 2, YARD_SIZE.x / 2 + 1, 4):
		for z in range(-YARD_SIZE.y / 2, YARD_SIZE.y / 2 + 1, 4):
			var pos = middle + to_road.orthogonal() * x + to_road * z
			if not is_inside(pos):
				return false
			var i = get_index_near(pos)
			if _road_distances[i] < road_width / 2 + 1 or _trail_distances[i] < 10:
				return false
	return true

# The roads with the most space for a building come last
func sort_by_space(points : Array[int], room : float = BUILDING_ROOM):
	points.sort_custom(func(a, b): return get_space(a, room) < get_space(b, room))

# How far a building at this road would be from the start and the closest building
func get_space(point : int, room : float = BUILDING_ROOM) -> float:
	var pos = get_building_position(point, room)
	if _road_distances[get_index_near(pos)] < BUILDING_ROOM:
		return 0.0 # Another road is too close
	var space = pos.distance_to(_road_points[_start_point])
	for i in _building_positions.size():
		space = min(space, get_distance_to_building(i, pos))
	return space

# A jump is a strip of asphalt that leaves the road, a ramp at the end of it, and a long, empty landing in the forest
func choose_jumps():
	_jump_distances.resize(_points_x * _points_z)
	_jump_distances.fill(hill_distance)
	for i in 3000: # Many of the random places don't fit, so try a lot of times
		if _jumps.size() == jump_count:
			break
		var road = road_lines.pick_random()
		if randf() < 0.5: # Some of the jumps are for the cars that drive the other way
			road = get_reversed(road)
		var point = randi_range(0, road.size() - 2)
		var direction = road[point].direction_to(road[point + 1]).rotated(JUMP_ANGLE * [-1, 1].pick_random())
		if is_jump_free(road[point], direction):
			add_jump(road[point], direction)

# There can't be a building, the cliff or another jump in the way, and you never land on a road
func is_jump_free(start : Vector2, direction : Vector2) -> bool:
	for meter in range(0, JUMP_ASPHALT + RAMP_LENGTH + LANDING_LENGTH, 2):
		var pos = start + direction * meter
		var to_side = direction.orthogonal() * LANDING_WIDTH
		if not is_inside(pos + to_side) or not is_inside(pos - to_side):
			return false
		var i = get_index_near(pos)
		if _trail_distances[i] < 15:
			return false
		if meter >= JUMP_ASPHALT and _road_distances[i] < road_width / 2 + LANDING_WIDTH:
			return false
	# The ramp can't lean much to the side, because then you land in the trees
	var foot = start + direction * JUMP_ASPHALT
	var side = direction.orthogonal() * 5
	if abs(get_big_hill(foot + side) - get_big_hill(foot - side)) > 1.0:
		return false
	# You land downhill. If you drive up a hill, the ramp doesn't make you fly
	return get_big_hill(foot + direction * (RAMP_LENGTH + LANDING_LENGTH)) < get_big_hill(foot)

# The asphalt counts as a road, and all of the jump counts as a trail, so nothing else is placed on it
func add_jump(start : Vector2, direction : Vector2):
	_jumps.append([start, direction])
	for meter in range(0, JUMP_ASPHALT + RAMP_LENGTH + LANDING_LENGTH, 2):
		var pos = start + direction * meter
		update_distances(_jump_distances, pos)
		if meter < JUMP_ASPHALT + RAMP_LENGTH:
			update_distances(_road_distances, pos)
		for side in [-0.5, 0, 0.5]:
			update_distances(_trail_distances, pos + direction.orthogonal() * side * LANDING_WIDTH)

# Trails go from one random place on the roads to another, through the forest
func make_trails():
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
	# The start, the buildings and the other trails need some space too
	return _trail_distances[get_index_near(start)] > 15 and _trail_distances[get_index_near(end)] > 15

func add_trail(start : Vector2, end : Vector2):
	var bend = (end - start) * 0.4
	var curve = Curve2D.new()
	curve.bake_interval = 1.0
	curve.add_point(start, Vector2.ZERO, bend.rotated(randf_range(-0.7, 0.7)))
	curve.add_point(end, -bend.rotated(randf_range(-0.7, 0.7)))
	for trail_point in curve.get_baked_points():
		update_distances(_trail_distances, trail_point)

# The parked cars can stand anywhere, also in the middle of the forest
func choose_car_places():
	for i in 1000: # Many of the random places don't fit, so try a lot of times
		if _parked_cars.size() == parked_car_count:
			break
		var pos = Vector2(randf_range(-0.5, 0.5) * map_width, randf_range(-0.5, 0.5) * map_length)
		var angle = randf_range(0, TAU)
		if is_car_place_free(pos):
			_parked_cars.append([pos, angle])
			for meter in range(-2, 3): # The ground under the car counts as a trail, so nothing else is placed there
				update_distances(_trail_distances, pos + Vector2.UP.rotated(-angle) * meter)

# Not on a road or a trail, or close to the start, a building or another parked car
func is_car_place_free(pos : Vector2) -> bool:
	if not is_inside(pos):
		return false
	var i = get_index_near(pos)
	return _road_distances[i] > road_width / 2 + 3 and _trail_distances[i] > 8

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

# The map is an oval. This is 0 in the middle of it, and 1 at the edge
func get_edge(pos : Vector2) -> float:
	return Vector2(pos.x / map_width * 2, pos.y / map_length * 2).length()

# 0 is inside the playing area, 1 is on top of the cliff
func get_cliff(pos : Vector2) -> float:
	var edge = get_edge(pos)
	edge += cliff_noise.get_noise_2dv(pos) * 0.1 # Makes the cliff zig-zag
	return smoothstep(0.91, 0.94, edge)

func get_big_hill(pos : Vector2) -> float:
	return road_noise.get_noise_2dv(pos) * road_height

func make_heights():
	_heights.resize(_points_x * _points_z)
	for z in _points_z:
		for x in _points_x:
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			# The roads and the jumps only have soft slopes. The hills get higher when you get away from them
			var hill_amount = smoothstep(road_width / 2 + 1, hill_distance, min(_road_distances[i], _jump_distances[i]))
			_heights[i] = get_big_hill(pos)
			_heights[i] += hill_noise.get_noise_2dv(pos) * hill_height * hill_amount
			# The ground is completely flat at a building, and slowly gets its normal height around it
			for building in _building_positions.size():
				var normal_amount = smoothstep(0, BUILDING_SLOPE, get_distance_to_building(building, pos))
				_heights[i] = lerp(get_big_hill(_building_positions[building]), _heights[i], normal_amount)
			_heights[i] += get_cliff(pos) * cliff_height * hill_amount

func make_ground():
	var vertices : PackedVector3Array
	var normals : PackedVector3Array
	var uvs : PackedVector2Array # The shader uses these to choose the color. x is the road distance, y is the mud
	var trail_uvs : PackedVector2Array # x is the trail distance, y is the building distance

	for z in _points_z:
		for x in _points_x:
			var i = get_index_at(x, z)
			var pos = get_ground_position(x, z)
			vertices.append(Vector3(pos.x, _heights[i], pos.y))
			normals.append(get_normal(x, z))
			uvs.append(Vector2(_road_distances[i] - road_width / 2, get_mud(pos)))
			var building_distances = range(_building_positions.size()).map(func(number): return get_distance_to_building(number, pos))
			trail_uvs.append(Vector2(_trail_distances[i], building_distances.min()) - Vector2.ONE * trail_width / 2)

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

	# The ground that the car and the player stand on. It is invisible
	for type in triangles:
		var corners : PackedVector3Array
		for i in triangles[type]:
			corners.append(vertices[i])
		var shape = CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		shape.shape.set_faces(corners)

		var ground = StaticBody3D.new()
		ground.name = type
		ground.add_to_group(type)
		ground.add_child(shape)
		add_child(ground)

	# The ground that you see
	for z in range(0, _points_z - 1, SQUARE_CELLS):
		for x in range(0, _points_x - 1, SQUARE_CELLS):
			draw_ground_square(x, z, vertices, normals, uvs, trail_uvs)

func draw_ground_square(start_x : int, start_z : int, vertices, normals, uvs, trail_uvs):
	var end_x = min(start_x + SQUARE_CELLS, _points_x - 1)
	var end_z = min(start_z + SQUARE_CELLS, _points_z - 1)
	var points_in_row = end_x - start_x + 1

	# Copy the points that are inside this square
	var square_vertices : PackedVector3Array
	var square_normals : PackedVector3Array
	var square_uvs : PackedVector2Array
	var square_trail_uvs : PackedVector2Array
	var triangles : PackedInt32Array
	for z in range(start_z, end_z + 1):
		for x in range(start_x, end_x + 1):
			var i = get_index_at(x, z)
			if x < end_x and z < end_z:
				var corner = square_vertices.size() # The number this point gets in the square
				var below = corner + points_in_row
				triangles.append_array([corner, corner + 1, below, corner + 1, below + 1, below])
			square_vertices.append(vertices[i])
			square_normals.append(normals[i])
			square_uvs.append(uvs[i])
			square_trail_uvs.append(trail_uvs[i])

	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = square_vertices
	arrays[Mesh.ARRAY_NORMAL] = square_normals
	arrays[Mesh.ARRAY_TEX_UV] = square_uvs
	arrays[Mesh.ARRAY_TEX_UV2] = square_trail_uvs
	arrays[Mesh.ARRAY_INDEX] = triangles

	var square = MeshInstance3D.new()
	square.mesh = ArrayMesh.new()
	square.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	square.material_override = ground_material
	square.set_layer_mask_value(3, true) # The camera for the minimap only sees layer 3
	add_child(square)

func get_normal(x : int, z : int) -> Vector3:
	var left = _heights[get_index_at(max(x - 1, 0), z)]
	var right = _heights[get_index_at(min(x + 1, _points_x - 1), z)]
	var back = _heights[get_index_at(x, max(z - 1, 0))]
	var front = _heights[get_index_at(x, min(z + 1, _points_z - 1))]
	return Vector3(left - right, CELL_SIZE * 2, back - front).normalized()

# More than 0 is mud, less than 0 is grass
func get_mud(pos : Vector2) -> float:
	return (mud_noise.get_noise_2dv(pos) + 1) / 2 - (1 - mud_amount)

# ---- Rubble, trees, cars, players and buildings ----

# Small stones along the edge of the road. They have no collision, so the car just drives over them
func place_rubble():
	var stones = {} # One list for each square of the map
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
				var square = Vector2i(x / SQUARE_CELLS, z / SQUARE_CELLS)
				stones.get_or_add(square, []).append(Transform3D(stone_basis, Vector3(pos.x, _heights[i], pos.y) + offset))

	# The Rubble node is empty. Every square gets a copy of it with its own stones
	for square in stones:
		var square_rubble = rubble.duplicate()
		square_rubble.multimesh = rubble.multimesh.duplicate()
		square_rubble.multimesh.instance_count = stones[square].size()
		for i in stones[square].size():
			square_rubble.multimesh.set_instance_transform(i, stones[square][i])
		square_rubble.visibility_range_end = tree_view_distance + SQUARE_CELLS * CELL_SIZE * 0.7 # It is measured from the middle of the square
		add_child(square_rubble)

# The ramp stands at the end of the asphalt, and leans with the slope
func place_ramps():
	for jump in _jumps:
		var foot = get_ground_transform(jump[0] + jump[1] * JUMP_ASPHALT, 0)
		var end = get_ground_point(jump[0] + jump[1] * (JUMP_ASPHALT + RAMP_LENGTH))
		var new_ramp = ramp.instantiate()
		new_ramp.transform = Transform3D(Basis.looking_at(end - foot.origin, foot.basis.y), foot.origin)
		add_child(new_ramp)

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
			# The roots are ramps. Only the player (layer 2) and the wheels (layer 6) feel them,
			# so the car rolls over them and doesn't crash into them. They are the last thing in the tree models
			tree.get_child(-1).collision_layer = 2 + 32
			tree.get_child(-1).collision_mask = 0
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

# Where in the row at the start a car is parked. Spot 0 is first, and the rest of the row is behind it
func get_start_spot(spot : int) -> int:
	var forward = -_start_side # 1 is the way the road points go, and -1 is the opposite way
	var first = _start_point + forward * int((parking_spots - 1) * PARKING_LENGTH / 2)
	return first - forward * int(spot * PARKING_LENGTH)

# Parks beside a road point. The road is always to the left of the car, so the driver's door is towards it.
# The distance is how far it stands from the edge of the road. Less than 0 is out on the road
func park(vehicle : Node3D, point : int, side : int, distance : float = 2.0):
	var back = get_ground_point(get_road_side(point + side, side, distance))
	var front = get_ground_point(get_road_side(point - side, side, distance))
	vehicle.global_position = (back + front) / 2 + Vector3.UP * 0.5
	vehicle.global_basis = Basis.looking_at(front - back)

# Everyone's own vehicle from the lobby. They stand in a row where the players start
func place_player_vehicles():
	for i in Network.choices.size():
		var choice = Network.choices.values()[i]
		if VehicleChoices.VEHICLES[choice[0]] == VehicleChoices.ROLLERBLADES:
			continue # They already have them on their feet (Players.gd)
		var new_car = add_vehicle(VehicleChoices.VEHICLES[choice[0]], "PlayerVehicle" + str(i), VehicleChoices.COLORS[choice[1]])
		park(new_car, get_start_spot(i), _start_side)

# Every player starts on the road, where the driver's door of their own vehicle is. They also respawn there
func get_player_start(number : int) -> Vector3:
	return get_ground_point(get_road_side(get_start_spot(number), _start_side, -1.0)) + Vector3.UP

func place_buildings():
	for i in _building_points.size():
		var building = garage
		if i > 0:
			building = gas_stations.pick_random().instantiate()
			add_child(building)

		building.global_position = get_ground_point(_building_positions[i])
		# The open side is towards the road
		var to_road = _road_points[_building_points[i]] - _building_positions[i]
		building.global_basis = Basis.looking_at(Vector3(to_road.x, 0, to_road.y))

# Everyone has the same seed, so all players get the same vehicles with the same colors and the same parts
func place_parked_cars():
	for i in _parked_cars.size():
		var new_car = add_vehicle(parked_vehicles[i % parked_vehicles.size()], "ParkedCar" + str(i), get_random_color())
		new_car.global_transform = get_ground_transform(_parked_cars[i][0], _parked_cars[i][1]).translated(Vector3.UP * 0.5)
		new_car.PARTS.remove_random_parts(missing_parts.pick_random())
		if randf() < dead_battery_chance:
			new_car.PARTS.kill_battery()

# Each part is a copy of a random part from one of the vehicles on the map.
# They lie on the markers under PartSpots in the gas station scenes, and you can move those around in the editor
func place_station_parts():
	for station in get_tree().get_nodes_in_group("GasStation"):
		var spots = station.get_node("PartSpots").get_children()
		for i in parts_per_station:
			var spot = spots.pop_at(randi() % spots.size())
			var parts = get_tree().get_nodes_in_group("Car").pick_random().PARTS
			var part = parts.add_loose_part(parts.parts.pick_random(), str(station.get_index()) + spot.name)
			part.lie_on(spot.global_transform)

# An empty vehicle. It has to have the same name for all players, so they can share it
func add_vehicle(vehicle : PackedScene, new_name : String, color : Color) -> Node3D:
	var new_car = vehicle.instantiate()
	new_car.name = new_name
	add_child(new_car)
	new_car.find_child("*_Model").color = color
	new_car.switches["Lights"] = false # They turn on when someone drives
	if "Siren light" in new_car.switches:
		new_car.switches["Siren light"] = false # So you can see which police car has policemen in it
	for model in new_car.find_children("*", "MeshInstance3D", true, false):
		model.visibility_range_end = tree_view_distance # Not drawn far away, like the trees
	return new_car

func get_random_color() -> Color:
	return Color.from_hsv(randf(), randf_range(0.2, 0.9), randf_range(0.1, 0.6))
