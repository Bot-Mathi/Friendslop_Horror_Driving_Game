extends "res://Scripts/Car/Part.gd"

# The doll. She is a part, so you can carry her and put her in a trunk (Part.gd). This is what she does:
# 1: CRAWL. She crawls slowly to the closest car, but not while someone looks at her
# 2: ON_CAR. She holds on to the car, and moves one pose closer to the driver each time nobody looks at her.
#    If nobody sits in the car, she stays in the same pose until someone does
# 3: WAIT. She hangs down from the roof, and waits for someone to sit in the car
# 4: PEEK. Someone sits there, and now you can't pull her off. She giggles, waits, and jumps. If they get out, she waits again
# 5: JUMP. She flies through the windshield. If they get out right now, she misses and falls off the car
# 6: ON_FACE. She blocks the view and suffocates them. Only a friend or a crash can remove her
# 7: CARRIED. Someone has her in their hands
# 8: IN_TRUNK. She crawls out after someone has sat in the car for a while, and then she is almost at the driver already
# 9: FLY. Someone dropped her, or a crash threw her off. When she lies still, it all starts again
# She can't come into Don's Place. If she is on a car or a player who gets there, she is thrown back at the road
# She can never die. The host decides everything, and the functions with @rpc tell the others.
# The poses are the markers under DollPoses in Car.tscn, PoliceCar.tscn and Vespa.tscn. Each child of DollPoses is one way
# to the driver, and she plays the animation with the same name as the marker. You can move the markers around in the editor

enum {CRAWL, ON_CAR, WAIT, PEEK, JUMP, ON_FACE, CARRIED, IN_TRUNK, FLY}

# The text next to her on the minimap
const TEXTS = {
	CRAWL: "1: Crawling to a car",
	ON_CAR: "2: On a car",
	WAIT: "3: Waiting for a driver",
	PEEK: "4: Jumps in a moment",
	JUMP: "5: Jumping",
	ON_FACE: "6: On a face",
	CARRIED: "7: Carried",
	IN_TRUNK: "8: In a trunk",
	FLY: "9: Flying",
}

const HALF_HEIGHT = 0.33 # This node is in the middle of her, and the markers are at her feet
const FACE_PLACE = Vector3(0, -0.14, -0.3) # In front of the eyes of the player
const LEAP_TIME = 0.3 # The jump: First she pulls herself back, and after this many seconds she lets go of the car
const JUMP_TIME = 0.7 # And now she is on the face. The animations Peek_Jump and Cling_Jump are just as long
const MISS_SPEED = Vector3(0, 4, 5) # Where she flies if she misses, seen from the car: Up and backwards
const CHECK_TIME = 0.1 # Seconds between each time she checks if someone looks at her
const SEND_TIME = 0.2 # Seconds between each time the host tells the others where she crawls
const VIEW_DISTANCE = 40.0 # Further away, it is too dark to see her
const THROW_OUT_SPEED = 8.0 # How hard she is thrown away from Don's Place
const HIT_DISTANCE = 0.9 # The box around a car is bigger than the car, so a look can stop this far in front of her
const VIEW_SIZE = Vector2(1.4, 0.8) # How much of the world fits on a screen, one meter in front of the eyes. Measured from the middle

@export var crawl_speed : float = 1.0
@export var grab_distance : float = 2.5 # How close to the middle of a car she has to be to climb on it
@export var grab_speed : float = 5.5 # She can't hold on to a car that drives faster than this (20 km/h)
@export var shortest_wait : float = 7.0 # If nobody looks at her, she still moves after 7 to 10 seconds
@export var longest_wait : float = 10.0
@export var peek_time : float = 7.5 # Seconds from she giggles until she jumps on your face
@export var damage : float = 5.0 # HP the player loses each second she is on their face
@export var shake_off_speed : float = 6.9 # A crash has to be faster than this to throw her off (25 km/h)

var map : Node3D # PlaceMonsters.gd sets this
var state : int = CRAWL
var _time : float = 0.0 # Seconds since she changed state or pose
var _wait : float = 0.0 # Seconds until she moves, even if nobody has looked at her
var _car : RigidBody3D # The car she holds on to
var _way : int = 0 # Which way she takes to the driver
var _pose : int = 0
var _victim : CharacterBody3D # The player she jumps on
var _is_watched : bool = false
var _was_watched : bool = false # Someone has looked at her since she moved
var _check_timer : float = 0.0
var _send_timer : float = 0.0
var _crawl_goal : Vector3 # Where she is on the host's computer
var _still_time : float = 0.0 # Seconds since she crawled

@onready var MODEL = $Doll
@onready var ANIMATION = $Doll/AnimationPlayer
@onready var MAP_MARKER = $MapMarker
@onready var CRAWL_LOOP = $CrawlLoop
@onready var GIGGLE = $Giggle # Picks a random one of three
@onready var WARNING = $Warning
@onready var JUMP_SOUND = $Jump
@onready var LAND = $LandOnFace
@onready var FLY_OFF = $FlyOff

func _ready():
	ANIMATION.add_animation_library("Car", preload("res://Scenes/Monsters/DollAnimations.tres"))
	_crawl_goal = global_position
	freeze = true
	collision_mask = 0 # Otherwise she is like a wall for the cars
	change_state(CRAWL, "Crawling")
	set_physics_process(false) # She waits until everyone is here
	Network.everyone_loaded.connect(start)

func start():
	CRAWL_LOOP.play()
	set_physics_process(true)

# The parts on the ground glow, but she is harder to find
func add_outlines():
	pass

func change_state(new_state : int, animation : String):
	state = new_state
	_time = 0.0
	_wait = randf_range(shortest_wait, longest_wait)
	_was_watched = false
	MAP_MARKER.text = TEXTS[state]
	ANIMATION.play(animation)
	if state != CRAWL:
		CRAWL_LOOP.stop()
	if _car != null and not state in [ON_CAR, WAIT, PEEK, JUMP]:
		_car.get_node("Damage").crash.disconnect(shake_off)
		_car = null
	if _victim != null and not state in [PEEK, JUMP, ON_FACE]:
		_victim.doll = null
		_victim = null

func _physics_process(delta: float) -> void:
	super(delta) # Runs the same function in Part.gd first
	_time += delta
	_check_timer -= delta
	if _check_timer <= 0:
		_check_timer = CHECK_TIME
		_is_watched = is_watched()
	if not is_instance_valid(_victim): # The player left the game
		_victim = null

	if state == CRAWL:
		crawl(delta)
	if state == JUMP and _victim != null:
		fly_to_face()
	if state == ON_FACE and _victim != null:
		_victim.take_damage(damage * delta)
	if multiplayer.is_server():
		act()

# What she decides to do. Only the host runs this
func act():
	if map.is_at_garage(global_position) and state != FLY:
		var to_road = -map.garage.global_basis.z
		fly_off.rpc((to_road + Vector3.UP * 0.5) * THROW_OUT_SPEED)
		return
	if (state == ON_CAR and is_empty(_car)) or (state == IN_TRUNK and is_empty(storage.CAR)):
		_time = 0.0 # So it starts when someone gets in
		_was_watched = false
		return

	match state:
		CRAWL:
			var car = get_closest_car()
			if car != null and not _is_watched and car.linear_velocity.length() < grab_speed:
				if global_position.distance_to(car.global_position) < grab_distance:
					climb_on.rpc(car.get_path(), get_random_way(car), 0)
		ON_CAR:
			if wants_to_move():
				climb_on.rpc(_car.get_path(), _way, _pose + 1)
		IN_TRUNK:
			if _time > _wait and not _is_watched:
				var way = get_random_way(storage.CAR)
				var poses = storage.CAR.get_node("DollPoses").get_child(way).get_child_count()
				climb_on.rpc(storage.CAR.get_path(), way, poses - 2) # The last one before she peeks
		WAIT:
			var person = get_person()
			if person != null:
				peek.rpc(person.get_path())
		PEEK:
			if not can_jump_on(_victim): # They got out, so she waits for the next one
				climb_on.rpc(_car.get_path(), _way, _pose)
			elif _time > peek_time:
				jump.rpc()
		JUMP:
			if not can_jump_on(_victim):
				fly_off.rpc(_car.linear_velocity + _car.global_basis * MISS_SPEED)
			elif _time > JUMP_TIME:
				jump_on_face.rpc(_victim.get_path())
		CARRIED:
			if _time > _wait:
				giggle.rpc()
		FLY:
			var is_still = _time > 1.0 and linear_velocity.length() < 0.3
			if (is_still or _time > 10.0) and not _is_watched:
				var place = global_position
				if map.is_at_garage(place): # She landed inside the fence, so she starts on the road outside
					place = map.get_ground_point(map._road_points[map._building_points[0]])
				start_crawling.rpc(place)

# As soon as someone looks away. If nobody looks at her at all, it takes a bit longer
func wants_to_move() -> bool:
	if _is_watched:
		_was_watched = true
		return false
	return _was_watched or _time > _wait

# ---- What she does. These run on everyone's computer ----
# Only the host calls them. They have "any_peer" because everything in a car belongs to the driver (control_from in Vehicle.gd)

@rpc("any_peer", "call_local")
func climb_on(car_path : NodePath, way : int, pose : int):
	if _car == null:
		_car = get_node(car_path)
		_car.get_node("Damage").crash.connect(shake_off)
	_way = way
	_pose = pose
	var marker = _car.get_node("DollPoses").get_child(way).get_child(pose)
	hold_on_to(marker, Vector3.UP * HALF_HEIGHT)

	var is_last = pose == marker.get_parent().get_child_count() - 1
	change_state(WAIT if is_last else ON_CAR, marker.name if marker.name == "Crawl" else "Car/" + marker.name)
	GIGGLE.play()

@rpc("any_peer", "call_local")
func peek(player_path : NodePath):
	change_state(PEEK, ANIMATION.assigned_animation) # The same pose, so she just stays there
	_victim = get_node(player_path)
	WARNING.play()

# From the last pose to the face. Peek and Cling have their own animation for it
@rpc("any_peer", "call_local")
func jump():
	change_state(JUMP, ANIMATION.assigned_animation + "_Jump")
	JUMP_SOUND.play()

@rpc("any_peer", "call_local")
func jump_on_face(player_path : NodePath):
	change_state(ON_FACE, "Face")
	_victim = get_node(player_path)
	_victim.doll = self
	hold_on_to(_victim.CAMERA, FACE_PLACE)
	rotation.y = PI # She looks at them
	SHAPE.disabled = _victim.is_multiplayer_authority() # You can't pull her off your own face
	LAND.play()

# A crash or a friend throws her away. She flies further than the people in the car
@rpc("any_peer", "call_local")
func fly_off(velocity : Vector3):
	var car = _victim.car if state == ON_FACE else _car
	if storage != null:
		car = storage.CAR
	if carrier != null:
		carrier.lose_carried()
	if car != null:
		add_collision_exception_with(car) # So she doesn't get stuck in it
	let_go(map, velocity)
	angular_velocity = Vector3(8, 3, 0)
	FLY_OFF.play()

@rpc("any_peer", "call_local")
func start_crawling(place : Vector3):
	let_go(map, Vector3.ZERO)
	freeze = true
	collision_mask = 0
	global_transform = Transform3D(Basis(), place)
	reset_physics_interpolation()
	_crawl_goal = place
	change_state(CRAWL, "Crawling")
	CRAWL_LOOP.play()

@rpc("any_peer", "call_local")
func giggle():
	_time = 0.0
	GIGGLE.play()

# She follows the car or the head that this node is a part of. The players can look at her, but nothing can hit her
func hold_on_to(node : Node3D, place : Vector3):
	carrier = null
	storage = null
	freeze = true
	SHAPE.disabled = false
	collision_layer = STORED_LAYERS[0]
	collision_mask = STORED_LAYERS[1]
	reparent(node)
	transform = Transform3D(Basis(), place)
	reset_physics_interpolation()

# The way from the marker to the face, while the animation plays. The car and the head can move at the same time
func fly_to_face():
	var marker = get_parent()
	var start = marker.global_transform.translated_local(Vector3.UP * HALF_HEIGHT)
	var face = _victim.CAMERA.global_transform * Transform3D(Basis(Vector3.UP, marker.rotation.y), FACE_PLACE)
	var flown = clamp((_time - LEAP_TIME) / (JUMP_TIME - LEAP_TIME), 0.0, 1.0)
	global_transform = start.interpolate_with(face, flown)

# The car she holds on to calls this when it crashes. If she is on a face, the player does it
func shake_off(crash_speed : float):
	if crash_speed > shake_off_speed:
		var car = _victim.car if state == ON_FACE else _car
		var side = sign(car.to_local(global_position).x) # A bit to the side too, so she doesn't hit the same tree
		fly_off(car.global_basis * Vector3(side * 6, 6, -crash_speed * 1.5))

# ---- Picking her up. The players call these, just like for the other parts ----

func pick_up(player : CharacterBody3D):
	super(player)
	change_state(CARRIED, "Stand")

func store(new_storage : Node3D, place : Transform3D):
	super(new_storage, place)
	change_state(IN_TRUNK, "Stand")

func let_go(new_map : Node, velocity : Vector3):
	super(new_map, velocity)
	change_state(FLY, "Face")

# She looks at you while you carry her
func get_carry_turn() -> Basis:
	return Basis(Vector3.UP, PI)

# And when you open the trunk
func get_turn(long_way : Vector3, thin_way : Vector3) -> Basis:
	return super(long_way, -thin_way)

func can_be_pulled_off() -> bool:
	return state in [ON_CAR, WAIT, ON_FACE]

# ---- Cars and players ----

# The police drive their own car, so she leaves it alone. The cars at Don's Place are behind his fence
func get_closest_car() -> RigidBody3D:
	var closest = null
	for car in get_tree().get_nodes_in_group("Car"):
		if car.driver >= 0 and not map.is_at_garage(car.global_position):
			if closest == null or global_position.distance_to(car.global_position) < global_position.distance_to(closest.global_position):
				closest = car
	return closest

func get_random_way(car : RigidBody3D) -> int:
	return randi() % car.get_node("DollPoses").get_child_count()

# The police have the number -1
func is_empty(car : RigidBody3D) -> bool:
	return car.driver <= 0 and car.passenger <= 0

# Someone who sits in the car. She takes the driver first
func get_person() -> CharacterBody3D:
	for id in [_car.driver, _car.passenger]:
		var player = map.get_node_or_null("../Players/" + str(id))
		if can_jump_on(player):
			return player
	return null

# Only someone who sits in the car she is on
func can_jump_on(player : CharacterBody3D) -> bool:
	return player != null and player.driving and player.car == _car and not player.is_dead and player.caught_by == null and player.doll == null

# ---- Crawling ----

# The host moves her, and the others follow. Everyone checks if she is watched, so nobody sees her move
func crawl(delta : float):
	var old_position = global_position
	if not _is_watched:
		if multiplayer.is_server():
			crawl_to_car(delta)
		else:
			global_position = global_position.move_toward(_crawl_goal, crawl_speed * 2 * delta)
	var is_still = global_position == old_position
	ANIMATION.speed_scale = 0.0 if is_still else 1.0

	# On your friends' computers she also stands still for a short moment each time she waits for the next message from the host
	_still_time = _still_time + delta if is_still else 0.0
	CRAWL_LOOP.stream_paused = _is_watched or _still_time > SEND_TIME

	_send_timer -= delta
	if multiplayer.is_server() and _send_timer <= 0 and global_position != _crawl_goal:
		_send_timer = SEND_TIME
		send_crawl.rpc(global_position, rotation.y)

@rpc("any_peer", "call_local")
func send_crawl(place : Vector3, yaw : float):
	_crawl_goal = place
	rotation.y = yaw

func crawl_to_car(delta : float):
	var car = get_closest_car()
	if car == null:
		return
	var direction = global_position.direction_to(car.global_position)

	# If a tree is in the way, she follows the side of it
	var ray = PhysicsRayQueryParameters3D.create(global_position, global_position + direction * 0.6, 1)
	var wall = get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty() and wall.normal.y < 0.5: # Not the ground
		var side = wall.normal.cross(Vector3.UP)
		direction = side if side.dot(direction) > 0 else -side

	rotation.y = atan2(-direction.x, -direction.z)
	var pos = Vector2(global_position.x, global_position.z) + Vector2(direction.x, direction.z).normalized() * crawl_speed * delta
	global_position = map.get_ground_point(pos) + Vector3.UP * HALF_HEIGHT

# ---- Eyes ----

func is_watched() -> bool:
	for player in map.get_node("../Players").get_children():
		if player is CharacterBody3D and not player.is_dead and can_see_me(player): # The waiting screen is also in there
			return true
	return false

func can_see_me(player : CharacterBody3D) -> bool:
	var eyes = player.CAMERA.global_position
	if eyes.distance_to(global_position) > VIEW_DISTANCE or is_hidden_from(player):
		return false

	var looking = Basis.from_euler(Vector3(player._relative_pitch, player._relative_yaw, 0))
	if player.driving: # In a car they look compared to the seat
		looking = player.CAMERA.global_basis
	var place = looking.inverse() * (global_position - eyes) # Where she is, seen from their eyes. Less than 0 is in front of them
	if place.z > 0 or abs(place.x / place.z) > VIEW_SIZE.x or abs(place.y / place.z) > VIEW_SIZE.y:
		return false

	# Trees, cars and the ground can be in the way, but not the car they sit in, or the one with an open trunk
	var ignored = []
	if player.driving:
		ignored.append(player.car.get_rid())
	if storage != null and storage.is_open:
		ignored.append(storage.CAR.get_rid())
	var ray = PhysicsRayQueryParameters3D.create(eyes, global_position, 1, ignored)
	var hit = get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.position.distance_to(global_position) < HIT_DISTANCE

# From inside the car she is on, you can't look through the roof, the doors or the back seat
func is_hidden_from(player : CharacterBody3D) -> bool:
	if not player.driving or player.car != get_parent().owner or player.car.is_in_group("Vespa"):
		return false
	var height = player.car.to_local(global_position).y
	return height < 1.0 or height > 1.8
