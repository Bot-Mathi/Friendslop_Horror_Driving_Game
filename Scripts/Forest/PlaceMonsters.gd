extends Node3D

# Places one kind of monster when the game starts, and then more and more of them as time goes by.
# PlacePoliceCars.gd, PlaceThinOnes.gd and PlaceDolls.gd use everything in here, and choose where their monster can be.
# Those nodes have to be below the Map node. The host decides when and where, and add_monster tells the others

@export var map : Node3D
@export var monster : PackedScene
@export_range(0, 10) var start_count : int = 1 # How many there are when the game starts
@export_range(0, 10) var most : int = 5 # When there are this many, no more of them come
@export var minutes_between : float = 5.0 # Minutes until the next one comes
@export var garage_distance : float = 80.0 # They never appear closer to Don's garage than this
@export var player_distance : float = 90.0 # The same for the players. The fog hides everything after 80 meters

var _count : int = 0 # How many there are now
var _timer : float = 0.0 # Seconds since the last one came

func _ready():
	set_physics_process(false) # The time starts when everyone is here
	Network.everyone_loaded.connect(set_physics_process.bind(true))
	for i in 1000: # Many of the random places don't fit, so try a lot of times
		if _count < start_count:
			try_random_place()

func _physics_process(delta: float) -> void:
	_timer += delta
	if multiplayer.is_server() and _count < most and _timer > minutes_between * 60:
		try_random_place() # If it doesn't fit, it tries again in the next frame

func try_random_place():
	var pos = get_random_place()
	if is_free(pos) and is_far_from_players(pos):
		if is_physics_processing():
			add_monster.rpc(get_transform_at(pos))
		else: # The game hasn't started, so everyone does this themselves with the same random numbers
			add_monster(get_transform_at(pos))

@rpc("call_local")
func add_monster(place : Transform3D):
	_count += 1
	_timer = 0.0
	var new_monster = monster.instantiate()
	new_monster.name = name + str(_count) # It has to have the same name for everyone
	new_monster.transform = place
	if "map" in new_monster: # The Thin One asks this node instead
		new_monster.map = map
	add_child(new_monster)
	if is_physics_processing():
		new_monster.start() # The first ones do this when everyone is done loading

# Anywhere on the map
func get_random_place() -> Vector2:
	return Vector2(randf_range(-0.5, 0.5) * map.map_width, randf_range(-0.5, 0.5) * map.map_length)

func is_free(pos : Vector2) -> bool:
	return map.is_inside(pos) and pos.distance_to(map._building_positions[0]) > garage_distance

# Standing on the ground, turned in a random direction
func get_transform_at(pos : Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, randf_range(0, TAU)), map.get_ground_point(pos))

func is_far_from_players(pos : Vector2) -> bool:
	for player in map.get_node("../Players").get_children():
		if player is CharacterBody3D and pos.distance_to(Vector2(player.global_position.x, player.global_position.z)) < player_distance:
			return false
	return pos.distance_to(map._road_points[map._start_point]) > player_distance # There are no players before the game starts
