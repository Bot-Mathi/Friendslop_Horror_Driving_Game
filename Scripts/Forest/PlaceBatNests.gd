extends Node3D

# Places the bats when the map is done. Each bat has a scrap pile and a tree in BatNest.tscn, and the trees around them are deleted.
# The pile lies next to a trail, so you can drive home again.
# This node has to be below the Map and Ramps nodes, and above everything that is placed in the forest

@export var map : Node3D
@export var nest : PackedScene
@export_range(0, 6) var bat_count : int = 1 # There can be fewer, if the forest has no room for all of them
@export_range(0, 12) var parts_on_pile : int = 8 # Random car parts that lie around each scrap pile
@export_range(0, 1) var car_on_pile_chance : float = 0.5 # How often there also is a car on it, that has all its parts

@export_group("Room")
@export var trail_distance : float = 12.0 # From the middle of the pile to the middle of the trail
@export var pile_room : float = 13.0 # There are no trees closer to the middle of the pile than this
@export var tree_room : float = 4.0 # The same for the bat's own tree
@export var pile_size : float = 8.0 # From the middle of the pile to its edge
@export var tree_distance : float = 12.7 # From the middle of the pile to the tree in BatNest.tscn
@export var steepest : float = 2.5 # Meters from the lowest to the highest ground under the pile and the tree
@export var start_distance : float = 100.0 # Meters from where the players start
@export var building_distance : float = 60.0 # Meters from Don's Place and the gas stations
@export var bat_distance : float = 80.0 # Meters between two bats

func _ready():
	for i in bat_count:
		choose_place()

# Tries many random places next to the trails, and uses the flattest one, so the ground doesn't cover the pile
func choose_place():
	var best_height = steepest
	var best_pos : Vector2
	var best_direction : Vector2
	for i in 500:
		var direction = Vector2.from_angle(randf_range(0, TAU)) # From the pile to the trail
		var pos = map._trail_points.pick_random() - direction * trail_distance
		if is_free(pos):
			var heights = get_heights(pos, direction)
			if heights.max() - heights.min() < best_height:
				best_height = heights.max() - heights.min()
				best_pos = pos
				best_direction = direction
	if best_height < steepest:
		place_nest(best_pos, best_direction)

func is_free(pos : Vector2) -> bool:
	if map.get_edge(pos) > 0.75 or pos.distance_to(map._road_points[map._start_point]) < start_distance:
		return false
	for building in map._building_positions:
		if pos.distance_to(building) < building_distance:
			return false
	for other in get_children():
		if pos.distance_to(Vector2(other.position.x, other.position.z)) < bat_distance:
			return false
	var i = map.get_index_near(pos)
	return map._road_distances[i] > pile_room + map.road_width and map._trail_distances[i] > trail_distance - 2

# How high the ground is under the tree, and at many points under the pile
func get_heights(pos : Vector2, direction : Vector2) -> Array:
	var heights = [map.get_ground_point(pos - direction * tree_distance).y]
	for i in 16:
		for distance in [0.3, 0.6, 1.0]:
			heights.append(map.get_ground_point(pos + Vector2.from_angle(TAU * i / 16) * pile_size * distance).y)
	return heights

# The bottom of the pile is at the lowest ground under it. The front is towards the trail, and the tree is behind it
func place_nest(pos : Vector2, direction : Vector2):
	var new_nest = nest.instantiate()
	new_nest.name = "BatNest" + str(get_child_count() + 1) # The bat has to have the same path for all players
	new_nest.position = Vector3(pos.x, get_heights(pos, direction).min(), pos.y)
	new_nest.basis = Basis.looking_at(Vector3(direction.x, 0, direction.y))
	add_child(new_nest)

	var tree = pos - direction * tree_distance
	map.clear_ground(pos, pos, pile_room)
	map.clear_ground(tree, tree, tree_room)

	# No part or car is placed under the ground
	for spot in new_nest.get_node("PartSpots").get_children() + new_nest.get_node("CarSpots").get_children():
		var ground = map.get_ground_point(Vector2(spot.global_position.x, spot.global_position.z))
		spot.global_position.y = max(spot.global_position.y, ground.y)
	map.place_parts(new_nest, parts_on_pile)
	if randf() < car_on_pile_chance:
		var new_car = map.add_vehicle(map.parked_vehicles.pick_random(), "CarOnPile" + str(get_child_count()), map.get_random_color())
		var car_spot = new_nest.get_node("CarSpots").get_children().pick_random()
		new_car.global_transform = car_spot.global_transform.translated(Vector3.UP * 0.5)
