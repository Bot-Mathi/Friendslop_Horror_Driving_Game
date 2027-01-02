extends CharacterBody3D

# One of the two dead policemen in the police car. This is what they do:
# 1: They sit in the car, and drive slowly around
# 2: The EMP killed a car, so they drive to it
# 3: They get out, walk to it and look inside. Each of them takes one side, and the one
#    furthest away runs until they can walk together. If he sees a player on the way, he does 5c
# 4: If someone sits there, he pulls them out. Then his ribcage opens, and spider legs come out and pull them in.
#    It takes 10 seconds, and they die when the ribs close. If nobody sits there, he looks around for them
#    If they stopped for a player who walks on the road, they do 5c right away
# 5a: After a kill he turns human again, and walks back to the police car
# 5b: If he sees nobody, he walks back to the police car
# 5c: If he sees a player, he runs after them until they are far away, or have been hidden for a while.
#     When he is close enough, he fires his tazer. Then the player is paralyzed, and he walks calmly over to grab them.
#     If the player drives, it stuns the car instead, so it stops. After 10 seconds the car works again
# 6: If the police car is stolen, they walk along the road and inspect every car that stands still.
#    They guard an empty car for a while, and if they find the police car, they take it back
# 7: If the bat drops the police car on its pile, they get out and look around for players. They wait there until everyone is gone
# When they walk or wait, they turn their heads all the time. In 5 and 6 they also stop sometimes and look behind them.
# A car can knock them over. While he grabs or kills a player, even a slow car does it, and then he lets go of them
# PoliceCar.gd does 1 and 2, and finds the way in 6. The host decides everything, and change_state tells the others

enum {SIT, GET_OUT, WALK, LOOK, GRAB, KILL, CLOSE, LOOK_AROUND, RUN, RETURN, WAIT, GET_IN, ON_FOOT, GUARD, TAZE, COLLECT, KNOCKED_OVER, GET_UP}

# The text next to him on the minimap. The two texts for SIT and RETURN are in get_state_text
const TEXTS = {
	GET_OUT: "3: Getting out",
	WALK: "3: Walking to the car",
	LOOK: "3: Looking into the car",
	GRAB: "4: Grabbing the player",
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
	KNOCKED_OVER: "Knocked over",
	GET_UP: "Getting up",
}

const DOOR_TIME = 1.0 # Seconds it takes to get in or out of the car
const LOOK_AROUND_TIME = 6.0 # Seconds it takes to turn all the way around
const TAZE_TIME = 0.7 # Seconds he aims before he fires. It fits the sound of the tazer
const GUARD_TIME = 45.0
const GUARD_CORNERS = [Vector3(-2, 0, -3.5), Vector3(2, 0, -3.5), Vector3(2, 0, 3.5), Vector3(-2, 0, 3.5)] # The way around the car
const LOOK_TIME = 4.0 # The rest of the times are how long the animations are
const GRAB_TIME = 1.8
const PULL_TIME = 0.6 # When in the grab he has hold of the player
const KILL_TIME = 10.0 # The player dies when it is over. Before that, a car can still save them
const CLOSE_TIME = 1.6

const HEAD_TURN = 70.0 # How many degrees he turns his head to each side
const HEAD_SPEED = 1.3 # Higher means he turns it faster
const LOOK_BACK_TIME = 2.0 # Seconds he stops and looks behind him

const KNOCK_OVER_SPEED = 6.9 # A slower car just pushes him. It is the same for the players
const SMALL_KNOCK_SPEED = 0.8 # Enough while he grabs or kills a player, so your friends can save you
const HIT_UP_SPEED = 4.0 # How fast he flies up. A slow car doesn't throw him that high
const SLIDE_BRAKE = 12.0 # How fast he stops sliding on the ground
const LIE_TIME = 2.0 # Seconds he lies still
const GET_UP_TIME = 1.5

const CAR_ROOM = 3.2 # How far from the middle of a car he has to be to walk around the end of it
const STUCK_TIME = 15.0
const TURN_SPEED = 4.0
const WALK_ANIMATION_SPEED = 0.6 # The walk animation fits this speed
const RUN_ANIMATION_SPEED = 5.0
const CATCH_UP_DISTANCE = 1.5 # He runs when he is this many meters behind the other policeman
const NETWORK_SMOOTHING = 10.0

@export var walk_speed : float = 1.35
@export var run_speed : float = 4.0 # The player walks 3.5 and sprints 6.5
@export var view_distance : float = 25.0 # How far away he can spot a player
@export var view_angle : float = 100.0 # It follows his head
@export var lose_distance : float = 30.0 # Get further away than this, and he gives up
@export var lose_time : float = 5.0 # The same if he hasn't seen you for this many seconds
@export var tazer_range : float = 4.0 # He stops and aims when you are this close
@export var tazer_length : float = 7.0 # How far it reaches when he fires. You can sprint away in time, but not walk
@export var tazer_car_range : float = 10.0 # The same for cars and the Vespa, both when he aims and when he fires
@export var tazer_wait : float = 20.0 # Seconds between two shots. The two policemen share it
@export var tazer_car_time : float = 10.0 # Seconds before a car works again
@export var reach : float = 1.8 # How close he has to be to grab you

var police_car : RigidBody3D
var own_door : StaticBody3D # The door in the police car next to his seat
var state : int = SIT
var _time : float = 0.0 # Seconds since the state changed
var _car : RigidBody3D # The car he is walking to
var _door : StaticBody3D # The door in that car he looks through
var _victim : CharacterBody3D # The player he is running after or killing
var _corner : int = 0 # The corner of the car he walks to while he guards it
var _unseen_time : float = 0.0 # Seconds since he saw the player he runs after
var _look_back_timer : float = 0.0 # Seconds until he looks behind him. Below 0 while he does it
var _behind : Vector3 # The place he looks at then
var _head_yaw : float = 0.0 # How far his head is turned. More than 0 is to the left
var _hit_by : RigidBody3D # The car that knocked him over
var _tazer_timer : float = 0.0 # Seconds until he can fire again
var _has_killed : bool = false # Since he got out of the police car
var _wall_time : float = 0.0 # Above 0 while he follows the side of something that is in the way
var _wall_direction : Vector3
var _wall_side : float = 1.0 # Which way around it he goes, 1 or -1
var _is_catching_up : bool = false # He runs, because the other policeman is closer to the car
var _old_position : Vector3 # Where he was in the last frame
var _speed : float = 0.0 # How fast he moves. It is smoothed, so the animation doesn't flicker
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
@onready var SOUNDS = $PoliceSounds
@onready var COLLISION = $CollisionShape3D
@onready var MAP_MARKER = $MapMarker
@onready var PLAYERS = police_car.map.get_node("../Players")

func _ready():
	MAP_MARKER.view_distance = view_distance
	MAP_MARKER.view_angle = view_angle
	change_state(SIT)
	if not own_door.is_in_group("Driver"):
		MAP_MARKER.text_height = 19.0 # Below the text of the other policeman, because they walk close together
	ANIMATION.mixer_applied.connect(turn_head)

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
	_is_catching_up = false
	_look_back_timer = randf_range(4, 8)
	SOUNDS.change_state(state)
	$Synchronizer.replication_interval = 1.0 if state == SIT else 0.05 # In the car, he just follows his seat
	COLLISION.disabled = state in [SIT, GET_OUT, GET_IN]
	MAP_MARKER.visible = not state in [SIT, GET_IN] # The police car has its own marker

	# This model can open its ribcage
	var is_open = state in [KILL, CLOSE]
	MODEL.visible = not is_open
	OPENED_MODEL.visible = is_open

	TAZER.visible = state in [RUN, TAZE, COLLECT]
	if state == RUN:
		_unseen_time = 0.0
		TAZER.remove_wire() # It isn't fired yet

	if state in [SIT, ON_FOOT]:
		for body in get_collision_exceptions(): # The things he had to walk through
			remove_collision_exception_with(body)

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
		LOOK_AROUND, WAIT, GET_UP:
			ANIMATION.play("Idle", 0.5)
		KNOCKED_OVER:
			ANIMATION.play("Idle", 0.1)
			if _victim != null and _victim.caught_by == self:
				_victim.get_released()
			_victim = null
		RUN:
			ANIMATION.play("Run", 0.3, run_speed / RUN_ANIMATION_SPEED)
		TAZE:
			ANIMATION.play("Aim", 0.1)
			TAZER.aim()
		LOOK:
			ANIMATION.play("Look", 0.3)
		GRAB:
			ANIMATION.play("Grab", 0.1)
		KILL:
			OPENED_MODEL.kill() # His hat falls off
			HAT.hide()
		CLOSE:
			if _victim != null:
				_victim.get_eaten()
				_victim = null
				_has_killed = true
			OPENED_ANIMATION.play("Close")

func get_state_text() -> String:
	if state == SIT and police_car.chased != null:
		return "2: Chasing a car"
	if state == SIT and police_car.walker != null:
		return "2: Stopping for a player"
	if state == SIT:
		return "1: Driving around" if police_car.target == null else "2: Driving to the EMP'ed car"
	if state == RETURN:
		return "5a: Returning after the kill" if _has_killed else "5b: Found nobody, returning"
	return TEXTS[state]

func _physics_process(delta: float) -> void:
	_time += delta
	MAP_MARKER.text = get_state_text()
	if not is_instance_valid(_victim): # The player left the game
		_victim = null

	if state in [SIT, GET_OUT, GET_IN]:
		climb()
	elif multiplayer.is_server():
		act(delta)
		move_and_slide()
	else: # The position only comes 20 times a second. In between, he keeps moving with the same speed, and glides towards it
		network_position += velocity * delta
		global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		rotation.y = lerp_angle(rotation.y, network_yaw, NETWORK_SMOOTHING * delta)

	if not state in [SIT, GET_OUT, GET_IN]: # Not exactly 90 degrees, because then Godot can't tell which way he points
		rotation = Vector3(deg_to_rad(-89) * get_lying(), rotation.y, 0) # 0, so he doesn't keep the angle of a police car on a hill
	if state in [WALK, RETURN, ON_FOOT, COLLECT, GUARD]: # He also stands still sometimes
		_speed = lerp(_speed, global_position.distance_to(_old_position) / delta, 5 * delta)
		if _speed > 2.5: # He catches up with the other policeman
			ANIMATION.play("Run", 0.3, run_speed / RUN_ANIMATION_SPEED)
		elif _speed > 0.3:
			ANIMATION.play("Walk", 0.5, walk_speed / WALK_ANIMATION_SPEED)
		else:
			ANIMATION.play("Idle", 0.5)
	_old_position = global_position

	var wanted_yaw = 0.0
	if state in [WALK, RETURN, ON_FOOT, GUARD, WAIT, LOOK_AROUND]:
		wanted_yaw = sin(_time * HEAD_SPEED) * deg_to_rad(HEAD_TURN)
	_head_yaw = lerp(_head_yaw, wanted_yaw, 5 * delta)
	MAP_MARKER.rotation.y = _head_yaw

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
	network_position = global_position # Where he starts to walk from, until the host sends the next one
	global_basis = police_car.global_basis

	if multiplayer.is_server() and _time > DOOR_TIME:
		if state == GET_OUT:
			_victim = police_car.walker # Null if they stopped for a car
			if _victim != null:
				change_state.rpc(RUN)
			else:
				change_state.rpc(LOOK_AROUND if police_car.is_dumped else WALK)
		elif state == GET_IN:
			change_state.rpc(SIT)

# What he does on foot. Only the host runs this
func act(delta : float):
	_tazer_timer -= delta
	if state in [KNOCKED_OVER, GET_UP]:
		lie_down(delta)
		return

	velocity = Vector3(0, min(velocity.y, 0) - 9.8 * delta, 0) # He stands still, unless he calls move() below
	if state in [RETURN, ON_FOOT] and is_looking_back(delta):
		return
	match state:
		WALK:
			if _car.linear_velocity.length() > 2 or police_car.map.is_at_garage(_car.global_position): # It drives away, or Don protects it
				go_home()
			elif walk_to(get_outside(_door), delta, get_walk_speed()):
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
					change_state.rpc(KILL)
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
		KILL:
			turn_from_car(delta)
			if _victim == null or _time > KILL_TIME:
				change_state.rpc(CLOSE)
		CLOSE:
			if _time > CLOSE_TIME:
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
			if _victim == null or _victim.is_dead or _victim.caught_by != null:
				go_home()
				return
			_unseen_time = 0.0 if can_see(_victim) else _unseen_time + delta
			if _unseen_time > lose_time or global_position.distance_to(_victim.global_position) > lose_distance:
				_car = police_car # So he goes home after he has looked around
				change_state.rpc(LOOK_AROUND)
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
				for man in police_car._policemen: # Otherwise they could take turns, and stun a car forever
					man._tazer_timer = tazer_wait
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
			else:
				run_after_player()
		WAIT:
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

# Every few seconds he stops and turns around. Returns true while he does it
func is_looking_back(delta : float) -> bool:
	_look_back_timer -= delta
	if _look_back_timer > 0:
		_behind = global_position + global_basis.z * 10
		return false
	if _look_back_timer < -LOOK_BACK_TIME:
		_look_back_timer = randf_range(4, 8)
	turn_to(_behind, delta)
	run_after_player()
	return true

# Turns the head after the animation has placed it
func turn_head():
	var skeleton = MODEL.get_node("Armature/Skeleton3D")
	var bone = skeleton.find_bone("Head")
	var pose = skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, pose * Quaternion(Vector3.UP, _head_yaw))

# ---- Hit by a car ----

# The car calls this when it drives into him, just like it does with the players. Only the host decides if it knocks him over
func hit_by_car(car : RigidBody3D):
	var hit_velocity = car.linear_velocity
	var needed_speed = SMALL_KNOCK_SPEED if state in [GRAB, KILL] else KNOCK_OVER_SPEED
	if not multiplayer.is_server() or state in [KNOCKED_OVER, GET_UP] or hit_velocity.length() < needed_speed:
		return
	if car.driver == police_car.POLICE: # Other policemen drive around him
		return

	_hit_by = car
	add_collision_exception_with(_hit_by)
	change_state.rpc(KNOCKED_OVER)
	car.CRASH_SOUNDS.hit_person.rpc()
	velocity = Vector3(hit_velocity.x, HIT_UP_SPEED * min(hit_velocity.length() / KNOCK_OVER_SPEED, 1.0), hit_velocity.z)
	rotation = Vector3(deg_to_rad(-89), atan2(-velocity.x, -velocity.z), 0)
	# The position is at the feet, so move it up and back to get the stomach in front of the car
	global_position += Vector3.UP - hit_velocity.normalized()

# He flies and slides along the ground, lies still for a while, and then gets up and looks around
func lie_down(delta : float):
	velocity += get_gravity() * delta
	if is_on_floor():
		velocity = velocity.move_toward(Vector3(0, velocity.y, 0), SLIDE_BRAKE * delta)

	if state == GET_UP and _time > GET_UP_TIME:
		remove_collision_exception_with(_hit_by)
		change_state.rpc(LOOK_AROUND)
	elif state == KNOCKED_OVER:
		if velocity.length() > 0.5:
			_time = 0.0
		elif _time > LIE_TIME:
			change_state.rpc(GET_UP)

# 1 is flat on the stomach, and 0 is standing
func get_lying() -> float:
	if state == KNOCKED_OVER:
		return 1.0
	return max(1.0 - _time / GET_UP_TIME, 0.0) if state == GET_UP else 0.0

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
	if is_safe(player):
		return false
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
		var looks_at = (-global_basis.z).rotated(Vector3.UP, _head_yaw)
		var is_in_front = looks_at.angle_to(way) < deg_to_rad(view_angle / 2)
		if is_in_front and way.length() < view_distance and can_see(player):
			return player
	return null

func can_see(player : CharacterBody3D) -> bool:
	return not is_safe(player) and not is_blocked(player.CAMERA.global_position, 1.7, player.car)

# He leaves everyone at Don's Place alone
func is_safe(player : CharacterBody3D) -> bool:
	return police_car.map.is_at_garage(player.global_position)

# If there is a tree, a car or the ground between him and the point. The height is where on his body he looks from.
# The car the player sits in doesn't block the view
func is_blocked(point : Vector3, height : float, players_car : RigidBody3D = null) -> bool:
	var from = global_position + Vector3.UP * height
	var ignored = [players_car.get_rid()] if players_car != null else []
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
	return not is_safe(player) and (player.is_tazed or (player.driving and not player.car.engine_works()))

@rpc("any_peer", "call_local")
func taze_player(player_path : NodePath):
	var player = get_node(player_path)
	TAZER.hit(player)
	if player.driving:
		player.car.stun_time = tazer_car_time
		police_car.target = player.car # So it brakes, just like after the EMP
	else:
		player.get_tazed()

@rpc("any_peer", "call_local")
func catch_player(player_path : NodePath):
	_victim = get_node(player_path)
	_victim.get_caught(self)
	SOUNDS.GRAB.play()

# Where the player hangs. He holds them around the upper arms, which are 1.2 meters above their feet.
# In the kill animation, the chest follows a bone called Victim, all the way into his ribcage
func get_hold_position() -> Vector3:
	if state == KILL:
		return get_bone_position("Victim") + Vector3.DOWN * 1.24 * get_victim_size()
	var hands = (get_bone_position("Hand_L") + get_bone_position("Hand_R")) / 2
	var hold_position = hands - global_basis.z * 0.08 + Vector3.DOWN * 1.2
	hold_position.y = max(hold_position.y, global_position.y) # Not under the ground
	return hold_position

# The ribcage is smaller than a player, so they are crushed on the way in. 1 is the normal size
func get_victim_size() -> float:
	return get_bone("Victim").basis.get_scale().y if state == KILL else 1.0

# What the player is forced to look at. In the kill animation it is a bone called View
func get_look_position() -> Vector3:
	return get_bone_position("View" if state == KILL else "Neck")

func get_bone_position(bone : String) -> Vector3:
	return get_bone(bone).origin

func get_bone(bone : String) -> Transform3D:
	var skeleton = (OPENED_MODEL if OPENED_MODEL.visible else MODEL).get_node("Armature/Skeleton3D")
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))

# ---- Moving ----

# Returns true when he is there
func walk_to(goal : Vector3, delta : float, speed : float = walk_speed) -> bool:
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

	move(get_way_around_car(goal) - global_position, speed, delta)
	return false

# The one furthest away runs until he is next to the other one, so they look into the car at the same time
func get_walk_speed() -> float:
	for man in police_car._policemen:
		if man != self and man.state in [WALK, LOOK]:
			var behind = get_distance_left() - man.get_distance_left()
			if behind > CATCH_UP_DISTANCE:
				_is_catching_up = true
			elif behind < 0.2:
				_is_catching_up = false
	return run_speed if _is_catching_up else walk_speed

# How far he has to walk to get to the door, also when he has to go around the car
func get_distance_left() -> float:
	var goal = get_outside(_door)
	var corner = get_way_around_car(goal)
	return global_position.distance_to(corner) + corner.distance_to(goal)

func move(direction : Vector3, speed : float, delta : float):
	direction.y = 0
	direction = direction.normalized()

	# If something is in the way, he follows the side of it until he can walk past it. He takes the shortest way around
	_wall_time -= delta
	if is_on_wall():
		if _wall_time <= 0: # He just walked into it
			_wall_side = 1.0 if get_wall_normal().signed_angle_to(direction, Vector3.UP) > 0 else -1.0
		_wall_time = 0.7
		_wall_direction = get_wall_normal().rotated(Vector3.UP, deg_to_rad(80 * _wall_side))
	elif _wall_time > 0 and is_blocked(global_position + Vector3.UP * 0.8 + direction * 2.5, 0.8):
		_wall_time = 0.7
	if _wall_time > 0:
		direction = _wall_direction

	turn_to(global_position + direction, delta)
	velocity = direction * speed + Vector3.UP * velocity.y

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
