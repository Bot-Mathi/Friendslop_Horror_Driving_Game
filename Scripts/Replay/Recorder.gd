extends Node

# Films the game, and saves the funny moments. When the game is over, everyone watches the best ones (Replay.gd).
# It is not a real video, because that would cost a lot of FPS. It only remembers where everything was, 20 times a second,
# and Replay.gd puts everything back there, and films it from the trees.
#
# The host decides what is funny, and save_clip tells the others. Each thing that happens gives points,
# and things that happen close to each other add up. Everyone saves the clip from their own computer.
# To make something new count, add it to look_at_player or look_at_car, and call add_points

const THINGS = ["Car", "Policeman", "ThinOne", "Player", "Part"] # Everything in these groups is filmed. The doll is a part
const PICTURES_PER_SECOND = 20.0
const LONGEST_CLIP = 15.0 # Seconds. The kill of the policeman fits in it
const TIME_BEFORE = 3.0 # How many seconds before the moment the clip starts
const TIME_AFTER = 3.0 # The clip ends when nothing has happened for this long
const SAME_PLACE = 30.0 # Things that happen closer to each other than this are in the same clip

@export var clip_count : int = 5 # Only the best clips are saved
@export var film_distance : float = 60.0 # Things further away than this from all the players are not filmed

@export_group("What is funny")
@export var fewest_points : float = 25.0 # Moments with fewer points than this are boring
@export var big_damage : float = 10.0 # HP lost at once. It gives one point for each HP
@export var long_airtime : float = 1.0 # Seconds a car has to be in the air
@export var airtime_points : float = 40.0 # For each second
@export var crash_points : float = 3.0 # For each m/s the car lost
@export var thrown_out_points : float = 40.0 # Fell or jumped out of a moving car
@export var caught_points : float = 60.0
@export var saved_points : float = 80.0 # Got away from a monster
@export var doll_points : float = 40.0 # She jumped on a face
@export var death_points : float = 50.0

var clips = [] # The best one is first
var _pictures = [] # Where everything was in the last seconds
var _picture_timer : float = 0.0
var _models = {} # The models inside each thing, so we don't have to find them every time

# Only the host uses these
var _moments = [] # What is happening right now
var _players_before = {} # How each player was in the last frame
var _airtimes = {} # Seconds each car has been in the air

func _ready():
	set_physics_process(false) # It starts when everyone is here
	Network.everyone_loaded.connect(set_physics_process.bind(true))

func _physics_process(delta: float) -> void:
	_picture_timer += delta
	if _picture_timer > 1 / PICTURES_PER_SECOND:
		_picture_timer -= 1 / PICTURES_PER_SECOND
		_pictures.append(take_picture())
		if _pictures.size() > LONGEST_CLIP * PICTURES_PER_SECOND:
			_pictures.pop_front()

	if multiplayer.is_server():
		for player in get_tree().get_nodes_in_group("Player"):
			look_at_player(player)
		for car in get_tree().get_nodes_in_group("Car"):
			look_at_car(car, delta)
		finish_moments(delta)

# ---- Filming ----

func take_picture() -> Dictionary:
	var picture = {}
	for group in THINGS:
		for thing in get_tree().get_nodes_in_group(group):
			if not thing in _models:
				_models[thing] = find_models(thing)
			if is_near_player(thing):
				picture[thing] = get_pose(thing)
	return picture

func is_near_player(thing : Node3D) -> bool:
	for player in get_tree().get_nodes_in_group("Player"):
		if player.global_position.distance_to(thing.global_position) < film_distance:
			return true
	return false

# Everything you can see, and the nodes they are inside. Not the hands in front of your own camera
func find_models(thing : Node3D) -> Array:
	return thing.find_children("*", "Node3D", true, false).filter(func(node):
		if thing.is_in_group("Player") and thing.CAMERA_POSITION.is_ancestor_of(node):
			return false
		return node is VisualInstance3D or not node.find_children("*", "VisualInstance3D", true, false).is_empty())

func get_pose(thing : Node3D) -> Dictionary:
	var pose = {"place": thing.global_transform, "models": _models[thing], "places": [], "visible": [], "bones": []}
	for model in _models[thing]:
		pose.places.append(model.transform)
		pose.visible.append(model.visible)
		if model is Skeleton3D:
			for bone in model.get_bone_count():
				pose.bones.append(model.get_bone_pose(bone))
	return pose

# ---- What is funny. Only the host does this ----

func look_at_player(player : CharacterBody3D):
	var before = _players_before.get(player)
	_players_before[player] = {"health": player.health, "driving": player.driving, "caught_by": player.caught_by, "doll": player.doll}
	if before == null:
		return

	if before.health - player.health > big_damage:
		add_points(player, before.health - player.health)
	if player.is_dead and before.health > 0:
		add_points(player, death_points)
	if player.is_down and before.driving:
		add_points(player, thrown_out_points)
	if player.doll != null and before.doll == null:
		add_points(player, doll_points)

	if player.caught_by != null:
		add_points(player, caught_points if before.caught_by == null else 0.0) # 0 just keeps filming while the monster has them
	elif before.caught_by != null and not player.is_dead:
		add_points(player, saved_points)

func look_at_car(car : RigidBody3D, delta : float):
	if not car in _airtimes:
		_airtimes[car] = 0.0
		car.get_node("Damage").crash.connect(car_crashed.bind(car))

	if is_in_air(car):
		_airtimes[car] += delta
	else:
		if _airtimes[car] > long_airtime and has_player(car):
			add_points(car, _airtimes[car] * airtime_points)
		_airtimes[car] = 0.0

func car_crashed(crash_speed : float, car : RigidBody3D):
	if has_player(car):
		add_points(car, crash_speed * crash_points)

# A car that lies on its roof is not in the air
func is_in_air(car : RigidBody3D) -> bool:
	return not car.WHEELS.any(func(wheel): return wheel.is_colliding()) and car.get_colliding_bodies().is_empty()

# The police have the number -1
func has_player(car : RigidBody3D) -> bool:
	return car.driver > 0 or car.passenger > 0

# The camera looks at the one who got the most points at once
func add_points(star : Node3D, points : float):
	for moment in _moments:
		if is_instance_valid(moment.star) and moment.star.global_position.distance_to(star.global_position) < SAME_PLACE:
			moment.points += points
			moment.quiet_time = 0.0
			if points > moment.most_points:
				moment.most_points = points
				moment.star = star
			return
	_moments.append({"star": star, "points": points, "most_points": points, "time": 0.0, "quiet_time": 0.0})

func finish_moments(delta : float):
	for moment in _moments.duplicate():
		moment.time += delta
		moment.quiet_time += delta
		if moment.quiet_time > TIME_AFTER or moment.time > LONGEST_CLIP - TIME_BEFORE:
			_moments.erase(moment)
			if moment.points > fewest_points and is_instance_valid(moment.star):
				save_clip.rpc(moment.star.get_path(), moment.points, moment.time + TIME_BEFORE)

# Runs for everyone. Saves the last seconds
@rpc("call_local")
func save_clip(star_path : NodePath, points : float, seconds : float):
	var pictures = _pictures.slice(-int(seconds * PICTURES_PER_SECOND))
	clips.append({"star": get_node_or_null(star_path), "points": points, "pictures": pictures})
	clips.sort_custom(func(a, b): return a.points > b.points)
	if clips.size() > clip_count:
		clips.pop_back()
