extends CharacterBody3D

# The Thin One. He is as tall and thin as the pines, and only light can stop him. This is what he does:
# 1: WANDER. He walks around between the trees, not far from the roads, until a player comes inside his radius. He notices them from all sides
# 2: STALK. He creeps towards the player, as long as they don't look directly at him
# 3: ATTACK. The player looked directly at him, also through the windows of a car, so he runs straight at them.
#    He is faster than walking, but not than sprinting
# 4: FLINCH. Light hits him, so he covers his face, and backs away to the side to get out of it. Then he tries again
# 5: GRAB. He is close enough, so he stretches out his long arm and takes the player, also out of a car through their own door
# 6: DRAG. He pulls the player away from the road, and they slowly lose health. Light makes him let go
# 7: FLEE. He runs into the dark for a while, and then he walks around again
# The roads don't scare him, but near Don's garage you are safe. The headlights only stop him if they hit him,
# so he takes you from the side. If you have a flashlight in your hand, stand under a streetlight or have the cabin light on,
# he sneaks around you and waits for it to go out. If you look at him from a car with the cabin light on, he runs up to your window
# and stands there, and he grabs you as soon as it goes out.
# Every light he is afraid of is in the group "Light". The host decides everything, and change_state tells the others

enum {WANDER, STALK, ATTACK, FLINCH, GRAB, DRAG, FLEE}

# The text next to him on the minimap
const TEXTS = {
	WANDER: "1: Walking around",
	STALK: "2: Stalking a player",
	ATTACK: "3: Attacking, you looked at him",
	FLINCH: "4: Afraid of the light",
	GRAB: "5: Grabbing",
	DRAG: "6: Dragging",
	FLEE: "7: Fleeing",
}

const CHECK_TIME = 0.1 # Seconds between each time he checks if he is in the light, and if someone looks at him
const WANDER_TIME = 25.0 # If he hasn't reached the place he walks to after this many seconds, he finds another one
const FLINCH_TIME = 5.0 # Seconds without light before he tries again
const REACH_TIME = 1.0 # Seconds from he stretches out his arm until he has you
const GRAB_TIME = 1.2 # How long the "Grab" animation is
const FLEE_TIME = 10.0

const BODY_HEIGHTS = [0.5, 1.7, 3.2] # The legs, the stomach and the head. The light only has to hit one of them
const LOOK_WIDTH = 1.0 # You look directly at him if the middle of your screen is less than this many meters from him
const VIEW_DISTANCE = 45.0 # Further away, the fog hides him
const WAIT_DISTANCE = 8.0 # How far away he sneaks around a player with light
const BODY_LENGTH = 1.5 # From the player's feet to their head, when he drags them
const DOOR_DISTANCE = 2.8 # He stands this far from the seat when he pulls them out of a car
const DOOR_WIDTH = 0.3 # How close he has to be to that place
const BLOCKED_DOOR_WIDTH = 1.2 # The same, if a tree is in the way
const CAR_LENGTH = 3.0 # When he is this far behind the middle of the car, he can walk around it
const SEAT_HEIGHT = 0.6 # Their head is this high above the seat when he starts to pull them out
const PULL_OUT_DISTANCE = 3.5 # When he is this far from the door, all of the player is outside the car
const LIGHT_DISTANCE = 25.0 # The headlights reach further, but there they are too weak to scare him
const OWN_LIGHT_DISTANCE = 1.5 # A light this close to a player is one they hold in their hand

const CREEP_ANIMATION_SPEED = 1.0 # The animations fit these speeds
const DRAG_ANIMATION_SPEED = 1.4
const TURN_SPEED = 4.0
const NETWORK_SMOOTHING = 10.0

@export var hunt_distance : float = 60.0 # How far away he notices you
@export var min_road_distance : float = 30.0 # When he walks around, he stays this many meters from the closest road
@export var max_road_distance : float = 60.0
@export var creep_speed : float = 2.0 # When he walks around or stalks you. The player walks 3.5
@export var run_speed : float = 4.5 # When he attacks or flees. The player sprints 6.5
@export var back_away_speed : float = 2.0
@export var drag_speed : float = 1.4
@export var reach : float = 2.0 # How close he has to be to grab you
@export var damage : float = 5.0 # HP the player loses each second he drags them

var state : int = WANDER
var _time : float = 0.0 # Seconds since the state changed
var _victim : CharacterBody3D # The player he stalks or drags
var _door : Node3D # The car door he pulls the player out through
var _check_timer : float = 0.0
var _is_lit : bool = false
var _is_looked_at : bool = false
var _goal : Vector3 # The place he walks to when he walks around
var _goal_timer : float = 0.0 # Seconds until he finds another place
var _away : Vector3 = Vector3.FORWARD # The way he goes to get away from the light or the road
var _side : float = 1.0 # Which way he steps out of the light. 1 is right for the one who shines, -1 is left
var _wall_time : float = 0.0 # Above 0 while he walks around something that is in the way
var _wall_direction : Vector3
var _wall_side : float = 1.0 # Which way around it he goes, 1 or -1

var network_position : Vector3 # The Synchronizer node sends these to everyone
var network_yaw : float

@onready var ANIMATION = $Thin_One/AnimationPlayer
@onready var SKELETON = $Thin_One/Armature/Skeleton3D
@onready var MAP_MARKER = $MapMarker
@onready var SOUNDS = $ThinOneSounds
@onready var FOREST = get_parent() # PlaceThinOnes.gd
@onready var PLAYERS = $"../../Players"

func _ready():
	network_position = global_position
	network_yaw = rotation.y
	MAP_MARKER.view_distance = hunt_distance
	change_state(WANDER)
	set_physics_process(false) # He waits until everyone is here
	Network.everyone_loaded.connect(start)

func start():
	$Synchronizer.public_visibility = true # Now it can send to the others
	set_physics_process(true)

# Runs for everyone, so they all see the same animation
@rpc("call_local")
func change_state(new_state : int):
	state = new_state
	_time = 0.0
	_goal_timer = 0.0
	MAP_MARKER.text = TEXTS[state]
	SOUNDS.change_state(state)
	if not state in [GRAB, DRAG]:
		let_go()

	match state:
		WANDER, STALK:
			ANIMATION.play("Creep", 0.5, creep_speed / CREEP_ANIMATION_SPEED)
		FLINCH:
			ANIMATION.play("Flinch", 0.2)
		GRAB:
			ANIMATION.play("Reach", 0.3, ANIMATION.get_animation("Reach").length / REACH_TIME)
		DRAG:
			ANIMATION.play("Drag", 0.3, drag_speed / DRAG_ANIMATION_SPEED)
		ATTACK, FLEE:
			ANIMATION.play("Creep", 0.2, run_speed / CREEP_ANIMATION_SPEED)

func _physics_process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_victim): # The player left the game
		_victim = null
	if state == DRAG and _victim != null:
		_victim.take_damage(damage * delta)
	if state == ATTACK: # He stands still when he waits outside a car
		if velocity.length() < 1.0:
			ANIMATION.play("Tree", 0.5)
		else:
			ANIMATION.play("Creep", 0.2, run_speed / CREEP_ANIMATION_SPEED)
	if state == FLINCH and not ANIMATION.is_playing(): # He has covered his face, and now he walks backwards
		ANIMATION.play("Creep", 0.4, -back_away_speed / CREEP_ANIMATION_SPEED)

	if multiplayer.is_server():
		check_surroundings(delta)
		act(delta)
		move_and_slide()
		network_position = global_position
		network_yaw = rotation.y
	else: # The position only comes 20 times a second. In between, he keeps moving with the same speed, and glides towards it
		network_position += velocity * delta
		global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		rotation.y = lerp_angle(rotation.y, network_yaw, NETWORK_SMOOTHING * delta)

# What he does. Only the host runs this
func act(delta : float):
	velocity = Vector3(0, min(velocity.y, 0) - 9.8 * delta, 0) # He stands still, unless he calls move() below
	if _is_lit and not state in [FLINCH, FLEE]:
		change_state.rpc(FLEE if has_victim() else FLINCH)

	match state:
		WANDER:
			_victim = find_victim()
			if _victim != null:
				change_state.rpc(STALK)
			else:
				walk_around(delta)
		STALK, ATTACK:
			_victim = find_victim()
			if _victim == null:
				change_state.rpc(WANDER)
			elif has_light(_victim): # He can't grab them now
				if state == STALK and _is_looked_at and _victim.driving: # They look at him through the windows
					change_state.rpc(ATTACK)
				elif state == STALK:
					sneak_around(delta)
				elif _victim.driving:
					go_to_victim(delta)
				else:
					change_state.rpc(STALK)
			elif is_in_reach(_victim):
				grab.rpc(_victim.get_path())
			elif state == STALK and _is_looked_at:
				change_state.rpc(ATTACK)
			else:
				go_to_victim(delta)
		FLINCH:
			if _is_lit:
				_time = 0.0
			turn_to(-_away, delta)
			move(_away, back_away_speed, delta)
			if _time > FLINCH_TIME:
				change_state.rpc(WANDER)
		GRAB:
			if _victim == null:
				change_state.rpc(WANDER)
			elif has_victim(): # He turns his back to the forest, so he can walk backwards into it
				turn_to(-_away, delta)
				if _time > REACH_TIME + GRAB_TIME:
					change_state.rpc(DRAG)
			else:
				var direction = global_position.direction_to(_victim.global_position)
				turn_to(direction, delta)
				if not _victim.driving and not is_in_reach(_victim, -0.5): # You can't just walk away from his arm
					move(direction, run_speed, delta)
				if _time > REACH_TIME:
					if is_in_reach(_victim, 0.5) and can_take(_victim) and not has_light(_victim):
						if _victim.driving:
							_victim.car.lock_handbrake.rpc(true) # Otherwise it could roll away down a hill
							_away = get_way_out(_victim)
						else:
							_away = FOREST.get_way_from_road(global_position)
						catch_victim.rpc()
					else: # The player got away or turned on a light in the last moment
						change_state.rpc(WANDER)
		DRAG:
			if _victim == null or _victim.is_dead:
				change_state.rpc(FLEE)
			else:
				if _door != null and is_out_of_car(): # Until then, he pulled them straight to the side
					_away = FOREST.get_way_from_road(global_position)
					close_door.rpc()
				turn_to(-_away, delta)
				move(_away, drag_speed, delta)
		FLEE:
			turn_to(_away, delta)
			move(_away, run_speed, delta)
			if _time > FLEE_TIME:
				change_state.rpc(WANDER)

# ---- The player ----

# Also opens the door, if the player sits in a car
@rpc("call_local")
func grab(player_path : NodePath):
	_victim = get_node(player_path)
	change_state(GRAB)
	if _victim.driving:
		_door = _victim.door.get_parent()
		_victim.car.open_doors.append(_door)

@rpc("call_local")
func catch_victim():
	if _victim != null:
		_victim.get_caught(self)
		ANIMATION.play("Grab", 0.1)
		SOUNDS.GRAB.play()

func let_go():
	if has_victim():
		_victim.get_dropped()
	_victim = null
	close_door()

@rpc("call_local")
func close_door():
	if _door != null:
		_door.owner.open_doors.erase(_door)
		_door = null

func has_victim() -> bool:
	return _victim != null and _victim.caught_by == self

# The player can't look away from his face until he starts to drag them
func is_grabbing() -> bool:
	return state == GRAB

# He holds the player's feet with this hand
func get_hand_position() -> Vector3:
	return SKELETON.to_global(SKELETON.get_bone_global_pose(SKELETON.find_bone("RightHand")).origin)

# The player's head slides along the ground. But when he pulls them out of a car, it starts in the seat and comes out through the door
func get_head_position() -> Vector3:
	var head = get_hand_position() - global_basis.z * BODY_LENGTH
	head.y = FOREST.map.get_ground_point(Vector2(head.x, head.z)).y + 0.25
	if _door != null:
		var seat = _door.get_node("seat_pos").global_position + Vector3.UP * SEAT_HEIGHT
		var distance = Vector2(head.x - seat.x, head.z - seat.z).length()
		head.y = lerp(seat.y, head.y, clamp(distance - 1.0, 0, 1)) # 1 meter from the seat they are out, and 2 meters away they are on the ground
	return head

# The direction straight out of the car, on the side where the player's door is
func get_way_out(player : CharacterBody3D) -> Vector3:
	var outside = player.door.get_parent().get_node("out_of_car_pos").global_position
	var way = player.car.global_basis.x * sign(player.car.to_local(outside).x)
	way.y = 0
	return way.normalized()

# Where he stands when he pulls them out. A bit in front of the seat, so they fit through the door
func get_place_outside(player : CharacterBody3D) -> Vector3:
	return player.global_position + get_way_out(player) * DOOR_DISTANCE - player.car.global_basis.z * 0.3

# If the player is free of the car, and he has left the road, so he can turn to the forest without going back to the car
func is_out_of_car() -> bool:
	if global_position.distance_to(_door.global_position) < PULL_OUT_DISTANCE:
		return false
	var road_distance = FOREST.get_road_distance(Vector2(global_position.x, global_position.z))
	return road_distance > FOREST.map.road_width and FOREST.get_way_from_road(global_position).dot(_away) > 0

# The closest player inside his radius. It doesn't matter which way he looks, or if something is between them
func find_victim() -> CharacterBody3D:
	var closest = null
	var distance = INF
	for player in get_players():
		var player_distance = global_position.distance_to(player.global_position)
		if player_distance > hunt_distance or not can_take(player) or FOREST.is_near_garage(player.global_position):
			continue
		if has_light(player): # He would rather hunt someone in the dark
			player_distance += hunt_distance
		if player_distance < distance:
			closest = player
			distance = player_distance
	return closest

func get_players() -> Array:
	return PLAYERS.get_children().filter(func(child): return child is CharacterBody3D) # The waiting screen is also in there

func can_take(player : CharacterBody3D) -> bool:
	return not player.is_down and not player.is_dead and player.caught_by == null

# In a car he can only reach them through their own door, so he has to stand right outside it
func is_in_reach(player : CharacterBody3D, extra : float = 0.0) -> bool:
	var way = player.global_position - global_position
	var distance = reach
	if player.driving:
		way = get_place_outside(player) - global_position
		distance = BLOCKED_DOOR_WIDTH if is_on_wall() else DOOR_WIDTH
	return Vector2(way.x, way.z).length() < distance + extra and abs(way.y) < 3.0

# ---- Light and eyes ----

func check_surroundings(delta : float):
	_check_timer -= delta
	if _check_timer > 0:
		return
	_check_timer = CHECK_TIME
	_is_looked_at = is_looked_at()
	_is_lit = false
	for height in BODY_HEIGHTS:
		var light = get_light_on(global_position + Vector3.UP * height)
		if light != null:
			_is_lit = true
			step_out_of(light)

# Backwards, but mostly to the side, so he gets out of the light faster. He takes the side he is closest to
func step_out_of(light : Light3D):
	var way = light.global_position.direction_to(global_position)
	if state != FLINCH: # He keeps the same side, also if the light follows him
		_side = 1.0 if way.dot(light.global_basis.x) > 0 else -1.0
	var right = way.cross(Vector3.UP).normalized()
	_away = (way + right * _side * 1.5).normalized()

# He can still stalk you then, but not grab you. The Vespa has no cabin light
func has_light(player : CharacterBody3D) -> bool:
	if player.driving and player.car.switches.has("Cabin light") and player.car.is_on("Cabin light"):
		return true
	var chest = player.global_position + Vector3.UP
	for light in get_tree().get_nodes_in_group("Light"):
		var is_headlight = player.driving and player.car.is_ancestor_of(light)
		if light.is_visible_in_tree() and not is_headlight and light.global_position.distance_to(chest) < OWN_LIGHT_DISTANCE:
			return true
	return get_light_on(chest) != null

# A light that shines on the point. It is null if the point is in the dark
func get_light_on(point : Vector3) -> Light3D:
	for light in get_tree().get_nodes_in_group("Light"):
		var way = point - light.global_position
		var light_range = light.omni_range if light is OmniLight3D else light.spot_range
		if way.length() > min(light_range, LIGHT_DISTANCE) or not light.is_visible_in_tree():
			continue
		if light is SpotLight3D and way.angle_to(-light.global_basis.z) > deg_to_rad(light.spot_angle):
			continue
		if not is_blocked(light.global_position, point):
			return light
	return null

# If he is right in the middle of a player's screen
func is_looked_at() -> bool:
	var feet = global_position + Vector3.UP * BODY_HEIGHTS[0]
	var head = global_position + Vector3.UP * BODY_HEIGHTS[-1]
	for player in get_players():
		if player.is_dead:
			continue
		var eyes = player.CAMERA.global_position
		var looking = Basis.from_euler(Vector3(player._relative_pitch, player._relative_yaw, 0))
		if player.driving: # In a car they look compared to the seat
			looking = player.CAMERA.global_basis

		# The point on his body that is closest to what they look at
		var points = Geometry3D.get_closest_points_between_segments(eyes, eyes - looking.z * VIEW_DISTANCE, feet, head)
		if points[0].distance_to(points[1]) < LOOK_WIDTH and not is_blocked(eyes, points[1], player.car):
			return true
	return false

# If there is a tree, a car or the ground between the points. The car the player sits in doesn't block the view
func is_blocked(from : Vector3, to : Vector3, players_car : RigidBody3D = null) -> bool:
	var ignored = [get_rid()]
	if players_car != null:
		ignored.append(players_car.get_rid())
	var ray = PhysicsRayQueryParameters3D.create(from, to, 1, ignored)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# ---- Moving ----

# Walks from one random place in the forest to the next
func walk_around(delta : float):
	_goal_timer -= delta
	if _goal_timer <= 0 or global_position.distance_to(_goal) < 3.0:
		_goal_timer = WANDER_TIME
		_goal = get_random_goal()
	var direction = global_position.direction_to(_goal)
	turn_to(direction, delta)
	move(direction, creep_speed, delta)

func go_to_victim(delta : float):
	var goal = _victim.global_position
	if is_in_reach(_victim): # The cabin light is on, so he stands outside the car and stares at them
		turn_to(global_position.direction_to(goal), delta)
		return
	if _victim.driving:
		goal = get_way_to_door(_victim)
	var direction = global_position.direction_to(goal)
	turn_to(direction, delta)
	move(direction, run_speed if state == ATTACK else creep_speed, delta)

# He stands outside the player's door. If he is on the other side, he walks behind the car first, where there are no headlights
func get_way_to_door(player : CharacterBody3D) -> Vector3:
	var car = player.car
	var way_out = get_way_out(player)
	var side = (global_position - car.global_position).dot(way_out) # Meters to the side of the car. Below 0 is the wrong side
	var behind = car.to_local(global_position).z
	if side > 1.0:
		return get_place_outside(player)
	if behind < CAR_LENGTH - 0.3:
		return car.to_global(Vector3.BACK * CAR_LENGTH) - way_out * 2.0
	return car.to_global(Vector3.BACK * CAR_LENGTH) + way_out * 2.0

# Walks in a circle around the player who has light. When it hits him, he turns around (_side)
func sneak_around(delta : float):
	var way = global_position.direction_to(_victim.global_position)
	var too_far = global_position.distance_to(_victim.global_position) - WAIT_DISTANCE # Below 0 if he is too close
	turn_to(way, delta) # He looks at them all the time
	move(way * clamp(too_far, -3, 3) - way.cross(Vector3.UP) * _side, creep_speed, delta)

# He tries some random places around him, and takes the one that fits best with how far from the road he wants to be
func get_random_goal() -> Vector3:
	var road_distance = randf_range(min_road_distance, max_road_distance)
	var goal = global_position + FOREST.get_way_from_road(global_position) * 10
	var smallest_miss = INF
	for i in 15:
		var offset = Vector2.from_angle(randf_range(0, TAU)) * randf_range(15, 40)
		var pos = Vector2(global_position.x, global_position.z) + offset
		var miss = abs(FOREST.get_road_distance(pos) - road_distance)
		if miss < smallest_miss and FOREST.is_free(pos):
			goal = FOREST.map.get_ground_point(pos)
			smallest_miss = miss
	return goal

# If something is in the way, he follows the side of it for a moment
func move(direction : Vector3, speed : float, delta : float):
	direction.y = 0
	direction = direction.normalized()
	_wall_time -= delta
	if is_on_wall():
		if _wall_time <= 0: # He just walked into it, so he takes the shortest way around
			_wall_side = 1.0 if get_wall_normal().signed_angle_to(direction, Vector3.UP) > 0 else -1.0
		_wall_time = 0.7
		_wall_direction = get_wall_normal().rotated(Vector3.UP, deg_to_rad(80 * _wall_side))
	if _wall_time > 0:
		direction = _wall_direction
	velocity = direction * speed + Vector3.UP * velocity.y

func turn_to(direction : Vector3, delta : float):
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), TURN_SPEED * delta)
