extends CharacterBody3D

# One of the two dead policemen in the police car. This is what they do:
# 1: They sit in the car, and drive slowly around
# 2: The EMP killed a car, so they drive to it
# 3: They get out, walk to it and look inside. Each of them takes one side. If he sees a player on the way, he does 5c
# 4: If someone sits there, he pulls them out, and holds them until they are dead. If not, he looks around for them
# 5a: After a kill he turns human again, and walks back to the police car
# 5b: If he sees nobody, he walks back to the police car
# 5c: If he sees a player, he runs after them until they are out of reach.
#     When he is close enough, he fires his tazer. Then the player is paralyzed, and he walks calmly over to grab them.
#     If the player drives, it kills the battery in the car instead, so it stops
# 6: If the police car is stolen, they walk along the road and inspect every car that stands still.
#    They guard an empty car for a while, and if they find the police car, they take it back
# PoliceCar.gd does 1 and 2, and finds the way in 6. The host decides everything, and change_state tells the others

enum {SIT, GET_OUT, WALK, LOOK, GRAB, OPEN, KILL, CLOSE, LOOK_AROUND, RUN, RETURN, WAIT, GET_IN, ON_FOOT, GUARD, TAZE, COLLECT}

# The text above his head. The two texts for SIT and RETURN are in get_state_text
const TEXTS = {
	GET_OUT: "3: Getting out",
	WALK: "3: Walking to the car",
	LOOK: "3: Looking into the car",
	GRAB: "4: Grabbing the player",
	OPEN: "4: Transforming",
	KILL: "4: Killing the player",
	CLOSE: "5a: Turning human again",
	LOOK_AROUND: "4: Looking around",
	RUN: "5c: Running after a player",
	WAIT: "Waiting for the other policeman",
	GET_IN: "5: Getting in",
	ON_FOOT: "6: Walking along the road",
	GUARD: "6: Guarding the car",
	TAZE: "5c: Aiming the tazer",
	COLLECT: "5c: Collecting the player",
}

const DOOR_TIME = 1.0 # Seconds it takes to get in or out of the car
const LOOK_AROUND_TIME = 6.0 # Seconds it takes to turn all the way around
const TAZE_TIME = 0.7 # Seconds he aims before he fires. It fits the sound of the tazer
const GUARD_TIME = 45.0
const GUARD_CORNERS = [Vector3(-2, 0, -3.5), Vector3(2, 0, -3.5), Vector3(2, 0, 3.5), Vector3(-2, 0, 3.5)] # The way around the car
const LOOK_TIME = 4.0 # The rest of the times are how long the animations are
const GRAB_TIME = 1.8
const PULL_TIME = 0.6 # When in the grab he has hold of the player
const OPEN_TIME = 1.6
const KILL_TIME = 2.0 # The shortest time he holds a player who is almost dead

const CAR_ROOM = 3.2 # How far from the middle of a car he has to be to walk around the end of it
const STUCK_TIME = 15.0
const TURN_SPEED = 4.0
const WALK_ANIMATION_SPEED = 0.6 # The walk animation fits this speed
const RUN_ANIMATION_SPEED = 5.0
const NETWORK_SMOOTHING = 10.0

@export var show_state : bool = true # Turn it off to hide the text above his head
@export var walk_speed : float = 1.35
@export var run_speed : float = 4.0 # The player walks 3.5 and sprints 6.5
@export var view_distance : float = 15.0 # How far away he can spot a player
@export var view_angle : float = 90.0
@export var lose_distance : float = 16.0 # Get further away than this, and he gives up
@export var damage : float = 10.0 # HP the player loses each second he holds them
@export var tazer_range : float = 4.0 # He stops and aims when you are this close
@export var tazer_length : float = 7.0 # How far it reaches when he fires. You can sprint away in time, but not walk
@export var tazer_car_range : float = 10.0 # The same for cars and the Vespa, both when he aims and when he fires
@export var tazer_wait : float = 8.0 # Seconds between two shots
@export var reach : float = 1.8 # How close he has to be to grab you

var police_car : RigidBody3D
var own_door : StaticBody3D # The door in the police car next to his seat
var state : int = SIT
var _time : float = 0.0 # Seconds since the state changed
var _car : RigidBody3D # The car he is walking to
var _door : StaticBody3D # The door in that car he looks through
var _victim : CharacterBody3D # The player he is running after or killing
var _corner : int = 0 # The corner of the car he walks to while he guards it
var _tazer_timer : float = 0.0 # Seconds until he can fire again
var _has_killed : bool = false # Since he got out of the police car
var _wall_time : float = 0.0 # Above 0 while he follows the side of something that is in the way
var _wall_direction : Vector3
var _old_position : Vector3 # Where he was in the last frame
var _stuck_time : float = 0.0 # Seconds since he got any closer to the door
var _closest : float = INF # The closest he has been to it

var network_position : Vector3 # The Synchronizer node sends these to everyone
var network_yaw : float

@onready var MODEL = $Police
@onready var OPENED_MODEL = $Police_Opened
@onready var ANIMATION = $Police/AnimationPlayer
@onready var OPENED_ANIMATION = $Police_Opened/AnimationPlayer
@onready var HAT = $Police/Armature/Skeleton3D/Hat
@onready var TAZER = $Police/Armature/Skeleton3D/Hand/Tazer
@onready var COLLISION = $CollisionShape3D
@onready var STATE_TEXT = $StateText
@onready var MAP_MARKER = $MapMarker
@onready var PLAYERS = police_car.map.get_node("../Players")

func _ready():
	MAP_MARKER.view_distance = view_distance
	MAP_MARKER.view_angle = view_angle
	change_state(SIT)
	STATE_TEXT.visible = show_state
	for man in police_car._policemen: # So they don't block the way for each other
		add_collision_exception_with(man)

# The host calls this
func inspect(car : RigidBody3D):
	choose_car(car)
	change_state.rpc(GET_OUT)

# The host calls this when they are on foot
func walk_to_car(car : RigidBody3D):
	choose_car(car)
	change_state.rpc(WALK)

# Runs for everyone, so they all see the same animation
@rpc("any_peer", "call_local")
func change_state(new_state : int):
	state = new_state
	_time = 0.0
	_closest = INF
	_stuck_time = 0.0
	COLLISION.disabled = state in [SIT, GET_OUT, GET_IN]
	MAP_MARKER.visible = not state in [SIT, GET_OUT, GET_IN] # The police car has its own marker

	# He is split open while he kills
	var is_open = state in [OPEN, KILL, CLOSE]
	MODEL.visible = not is_open
	OPENED_MODEL.visible = is_open

	TAZER.visible = state in [RUN, TAZE, COLLECT]
	if state == RUN: # It isn't fired yet
		TAZER.remove_wire()

	# The car door is open while he climbs through it
	var car_door = own_door.get_parent()
	police_car.open_doors.erase(car_door)
	if state in [GET_OUT, GET_IN]:
		police_car.open_doors.append(car_door)

	match state:
		SIT, GET_IN:
			ANIMATION.play("Sit_Drive" if own_door.is_in_group("Driver") else "Sit", DOOR_TIME)
		GET_OUT:
			ANIMATION.play("Idle", DOOR_TIME)
			_has_killed = false
		LOOK_AROUND, WAIT:
			ANIMATION.play("Idle", 0.5)
		WALK, RETURN, ON_FOOT, COLLECT:
			ANIMATION.play("Walk", 0.5, walk_speed / WALK_ANIMATION_SPEED)
		GUARD: # One of them stands still, and the other one walks around the car
			if own_door.is_in_group("Driver"):
				ANIMATION.play("Idle", 0.5)
			else:
				ANIMATION.play("Walk", 0.5, walk_speed / WALK_ANIMATION_SPEED)
		RUN:
			ANIMATION.play("Run", 0.3, run_speed / RUN_ANIMATION_SPEED)
		TAZE:
			ANIMATION.play("Aim", 0.1)
			TAZER.aim()
		LOOK:
			ANIMATION.play("Look", 0.3)
		GRAB:
			ANIMATION.play("Grab", 0.1)
		OPEN:
			OPENED_MODEL.open() # His hat falls off
			HAT.hide()
		KILL:
			OPENED_ANIMATION.play("Hold", 0.3)
			_has_killed = true
		CLOSE:
			if _victim != null:
				_victim.get_released()
				_victim = null
			OPENED_ANIMATION.play_backwards("Open")

func get_state_text() -> String:
	if state == SIT:
		return "1: Driving around" if police_car.target == null else "2: Driving to the EMP'ed car"
	if state == RETURN:
		return "5a: Returning after the kill" if _has_killed else "5b: Found nobody, returning"
	return TEXTS[state]

func _physics_process(delta: float) -> void:
	_time += delta
	STATE_TEXT.text = get_state_text()
	if not is_instance_valid(_victim): # The player left the game
		_victim = null
	if state == KILL and _victim != null:
		_victim.take_damage(damage * delta)

	if state in [SIT, GET_OUT, GET_IN]:
		climb()
	elif multiplayer.is_server():
		act(delta)
	else: # The position only comes 20 times a second, so he glides towards it
		global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		rotation.y = lerp_angle(rotation.y, network_yaw, NETWORK_SMOOTHING * delta)

	if state == ON_FOOT:
		var is_walking = global_position.distance_to(_old_position) > 0.3 * delta
		ANIMATION.play("Walk" if is_walking else "Idle", 0.5, walk_speed / WALK_ANIMATION_SPEED if is_walking else 1.0)
	_old_position = global_position

	if multiplayer.is_server():
		network_position = global_position
		network_yaw = rotation.y

# Moves him between his seat and the ground outside. The origin of the model is on the ground, right under the seat
func climb():
	var side = -0.44 if own_door.is_in_group("Driver") else 0.44
	var inside = police_car.to_global(Vector3(side, 0, 0))
	var outside = get_outside(own_door)
	var part = 0.0
	if state == GET_OUT:
		part = min(_time / DOOR_TIME, 1.0)
	elif state == GET_IN:
		part = 1.0 - min(_time / DOOR_TIME, 1.0)
	global_position = inside.lerp(outside, part)
	global_basis = police_car.global_basis

	if multiplayer.is_server() and _time > DOOR_TIME:
		if state == GET_OUT:
			change_state.rpc(WALK)
		elif state == GET_IN:
			change_state.rpc(SIT)

# What he does on foot. Only the host runs this
func act(delta : float):
	_tazer_timer -= delta
	match state:
		WALK:
			if _car.linear_velocity.length() > 2: # It drives away
				go_home()
			elif walk_to(get_outside(_door), delta):
				change_state.rpc(LOOK)
			else:
				run_after_player()
		LOOK:
			turn_to(_door.global_position, delta)
			if _time > LOOK_TIME:
				_victim = get_person()
				change_state.rpc(LOOK_AROUND if _victim == null else GRAB)
		GRAB:
			if _victim == null: # The player left the game
				change_state.rpc(LOOK_AROUND)
			elif _victim.caught_by == self:
				turn_from_car(delta)
				if _time > GRAB_TIME:
					change_state.rpc(OPEN)
			else:
				turn_to(_victim.global_position, delta)
				if _time > PULL_TIME:
					if is_in_reach(_victim, 0.3) and _victim.caught_by == null and not _victim.is_dead:
						if _victim.driving:
							choose_car(_victim.car)
							_car.lock_handbrake.rpc(true) # Otherwise it could roll away down a hill
						catch_player.rpc(_victim.get_path())
					else: # The player got away in the last moment
						change_state.rpc(LOOK_AROUND)
		OPEN:
			turn_from_car(delta)
			if _time > OPEN_TIME:
				change_state.rpc(KILL)
		KILL:
			if _victim == null or (_victim.is_dead and _time > KILL_TIME):
				change_state.rpc(CLOSE)
		CLOSE:
			if _time > OPEN_TIME:
				go_home()
		LOOK_AROUND:
			rotate_y(TAU / LOOK_AROUND_TIME * delta)
			run_after_player()
			if _victim == null and _time > LOOK_AROUND_TIME:
				if police_car.is_stolen and _car != police_car:
					change_state.rpc(GUARD)
				else:
					go_home()
		RUN:
			if _victim == null or _victim.is_dead or _victim.caught_by != null or global_position.distance_to(_victim.global_position) > lose_distance:
				go_home()
			elif is_in_reach(_victim) and not drives_fast(_victim):
				change_state.rpc(GRAB)
			elif can_not_escape(_victim): # The other policeman hit them
				change_state.rpc(COLLECT)
			elif can_taze(_victim, tazer_range):
				change_state.rpc(TAZE)
			else:
				move(global_position.direction_to(_victim.global_position), run_speed, delta)
		TAZE:
			if _victim == null: # The player left the game
				change_state.rpc(LOOK_AROUND)
				return
			turn_to(_victim.global_position, delta)
			if _time > TAZE_TIME:
				var is_hit = can_taze(_victim, tazer_length)
				_tazer_timer = tazer_wait
				if is_hit:
					taze_player.rpc(_victim.get_path())
				change_state.rpc(COLLECT if is_hit else RUN)
		COLLECT:
			if _victim == null or _victim.is_dead or _victim.caught_by != null:
				go_home()
			elif is_in_reach(_victim):
				change_state.rpc(GRAB)
			elif can_not_escape(_victim):
				move(global_position.direction_to(_victim.global_position), walk_speed, delta)
			else:
				change_state.rpc(RUN)
		RETURN:
			if police_car.is_stolen or walk_to(get_outside(_door), delta):
				change_state.rpc(WAIT)
		WAIT:
			if police_car.is_stolen:
				run_after_player()
		ON_FOOT:
			if not police_car.are_policemen(ON_FOOT): # The other one saw a player, so he waits until he is done
				change_state.rpc(WAIT)
				return
			var side = -1.0 if own_door.is_in_group("Driver") else 1.0
			var way = police_car.get_foot_goal(side) - global_position
			if Vector2(way.x, way.z).length() > 0.5: # Otherwise he waits there until the other one catches up
				move(way, walk_speed, delta)
			run_after_player()
		GUARD:
			if own_door.is_in_group("Driver"):
				turn_from_car(delta)
			elif walk_to(_car.to_global(GUARD_CORNERS[_corner]), delta):
				_corner = (_corner + 1) % 4
				_closest = INF
			if get_person() != null:
				change_state.rpc(WALK)
			elif _time > GUARD_TIME or _car.linear_velocity.length() > 2:
				go_home()
			run_after_player()

# Back to his own seat. If the police car is stolen, he waits for the other policeman, and then they walk along the road
func go_home():
	_car = police_car
	_door = own_door
	change_state.rpc(WAIT if police_car.is_stolen else RETURN)

func run_after_player():
	_victim = find_player()
	if _victim != null:
		change_state.rpc(RUN)

# ---- Doors and people ----

# They walk on each side of the car. If it points towards them, its left side is on their right.
# Both ask from the place of the first policeman, so they never choose the same side
func choose_car(car : RigidBody3D):
	_car = car
	var is_facing_us = car.to_local(police_car._policemen[0].global_position).z < 0
	for door in car.find_children("*", "StaticBody3D", true, false):
		if door.is_in_group("Chair") and door.is_in_group("Driver") == (own_door.is_in_group("Driver") != is_facing_us):
			_door = door

func get_outside(door : StaticBody3D) -> Vector3:
	var outside = door.get_parent().get_node("out_of_car_pos").global_position
	if door.owner.is_in_group("Vespa") and not door.is_in_group("Driver"):
		# Both players get off the Vespa on the left side, so one of the policemen has to take the right side
		outside = door.owner.to_global(door.owner.to_local(outside) * Vector3(-1, 1, 1))
	return outside

# The player in the seat behind the door. The player nodes are named after their id
func get_person() -> CharacterBody3D:
	var id = _car.driver if _door.is_in_group("Driver") else _car.passenger
	return PLAYERS.get_node_or_null(str(id))

# He can also reach up to a player who stands on a car. When he has started to grab, he reaches a bit further
func is_in_reach(player : CharacterBody3D, extra : float = 0.0) -> bool:
	var way = player.global_position - global_position
	return Vector2(way.x, way.z).length() < reach + extra and abs(way.y) < 2.5

# A player he can see right now. You can hide behind trees and cars, and it helps to crouch.
# He also goes after players in a car or on the Vespa. If it drives faster than he can run, he has to use the tazer
func find_player() -> CharacterBody3D:
	for player in PLAYERS.get_children():
		if not player is CharacterBody3D or player.is_down or player.caught_by != null:
			continue
		if state == WALK and player.driving and player.car == _car: # He is already on his way to them
			continue
		if drives_fast(player) and not can_taze(player, tazer_range):
			continue
		var way = player.global_position - global_position
		var is_in_front = (-global_basis.z).angle_to(way) < deg_to_rad(view_angle / 2)
		if is_in_front and way.length() < view_distance and can_see(player):
			return player
	return null

func can_see(player : CharacterBody3D) -> bool:
	return not is_blocked(player.CAMERA.global_position, 1.7, player.car)

# If there is a tree, a car or the ground between him and the point. The height is where on his body he looks from.
# The policemen don't block the view, and neither does the car the player sits in
func is_blocked(point : Vector3, height : float, players_car : RigidBody3D = null) -> bool:
	var from = global_position + Vector3.UP * height
	var ignored = police_car._policemen.map(func(man): return man.get_rid())
	if players_car != null:
		ignored.append(players_car.get_rid())
	var ray = PhysicsRayQueryParameters3D.create(from, point, 1, ignored)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# The distance is for players on foot
func can_taze(player : CharacterBody3D, distance : float) -> bool:
	if _tazer_timer > 0 or player.is_down or player.caught_by != null or can_not_escape(player):
		return false
	if player.driving:
		distance = tazer_car_range
	return global_position.distance_to(player.global_position) < distance and can_see(player)

# Faster than he can run
func drives_fast(player : CharacterBody3D) -> bool:
	return player.driving and player.car.linear_velocity.length() > run_speed

# He is paralyzed, or sits in a car that can't drive
func can_not_escape(player : CharacterBody3D) -> bool:
	return player.is_tazed or (player.driving and not player.car.engine_works())

@rpc("any_peer", "call_local")
func taze_player(player_path : NodePath):
	var player = get_node(player_path)
	TAZER.hit(player)
	if player.driving:
		player.car.PARTS.kill_battery()
		police_car.target = player.car # So it brakes, just like after the EMP
	else:
		player.get_tazed()

@rpc("any_peer", "call_local")
func catch_player(player_path : NodePath):
	_victim = get_node(player_path)
	_victim.get_caught(self)

# Where the player hangs. He holds them around the chest, which is 1.24 meters above their feet
func get_hold_position() -> Vector3:
	var hands = (get_bone_position("Hand_L") + get_bone_position("Hand_R")) / 2
	var hold_position = hands - global_basis.z * 0.12 + Vector3.DOWN * 1.24
	hold_position.y = max(hold_position.y, global_position.y) # Not under the ground
	return hold_position

func get_mouth_position() -> Vector3:
	return get_bone_position("Neck")

func get_bone_position(bone : String) -> Vector3:
	var skeleton = (OPENED_MODEL if OPENED_MODEL.visible else MODEL).get_node("Armature/Skeleton3D")
	return skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)

# ---- Moving ----

# Returns true when he is there
func walk_to(goal : Vector3, delta : float) -> bool:
	var way = goal - global_position
	way.y = 0
	if way.length() < 0.3 or (is_on_wall() and way.length() < 1.0):
		return true

	# How long it is since he got any closer
	_stuck_time += delta
	if way.length() < _closest - 0.5:
		_closest = way.length()
		_stuck_time = 0.0
	if _stuck_time > STUCK_TIME: # He can't find a way around it, so he walks right through it
		for i in get_slide_collision_count():
			var collision = get_slide_collision(i)
			if collision.get_normal().y < 0.5: # Not the ground
				add_collision_exception_with(collision.get_collider())

	move(get_way_around_car(goal) - global_position, walk_speed, delta)
	return false

func move(direction : Vector3, speed : float, delta : float):
	direction.y = 0
	direction = direction.normalized()

	# If something is in the way, he follows the side of it until he can walk past it. Each of them goes around on his own side
	_wall_time -= delta
	if is_on_wall():
		_wall_time = 0.7
		_wall_direction = get_wall_normal().rotated(Vector3.UP, deg_to_rad(-80 if own_door.is_in_group("Driver") else 80))
	elif _wall_time > 0 and is_blocked(global_position + Vector3.UP * 0.8 + direction * 2.5, 0.8):
		_wall_time = 0.7
	if _wall_time > 0:
		direction = _wall_direction

	turn_to(global_position + direction, delta)
	velocity = direction * speed + Vector3.UP * (min(velocity.y, 0) - 9.8 * delta)
	move_and_slide()

# If the door is on the other side of the car, he first walks to a corner of the car
func get_way_around_car(goal : Vector3) -> Vector3:
	var pos = _car.to_local(global_position) # x is how far he is to the side of the car, and z is how far behind it
	var room = abs(_car.to_local(goal).x) # How far to the side of the car he has to be
	var side = sign(_car.to_local(goal).x)
	if pos.x * side > room - 0.1:
		return goal
	if abs(pos.z) < CAR_ROOM - 0.3: # He is next to the car, but on the wrong side
		side = sign(pos.x)
	return _car.to_global(Vector3(side * room, 0, sign(pos.z) * CAR_ROOM))

func turn_to(point : Vector3, delta : float):
	var direction = global_position.direction_to(point)
	rotation = Vector3(0, lerp_angle(rotation.y, atan2(-direction.x, -direction.z), TURN_SPEED * delta), 0)

# So there is room for the player in front of him
func turn_from_car(delta : float):
	turn_to(2 * global_position - _door.global_position, delta)
