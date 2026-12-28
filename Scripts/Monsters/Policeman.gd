extends CharacterBody3D

# One of the two dead policemen in the police car. He never hurries.
# He walks to a car, bends down and looks in. If someone sits there, he pulls them out, splits open and kills them.
# If the seat is empty, he turns around and stares into the forest for a while. He knows that they are out there.
# Then he walks back to the police car. If someone has taken it, he keeps walking after it.
# The host decides what he does, and change_state tells everyone

enum {SIT, GET_OUT, WALK, LOOK, STARE, GRAB, OPEN, KILL, WAIT_AT_HOME, GET_IN}

const DOOR_TIME = 1.5 # Seconds it takes to get in or out of the car
const STARE_TIME = 5.0
const LOOK_TIME = 4.0 # The rest of the times are how long the animations are
const GRAB_TIME = 1.8
const PULL_TIME = 0.6 # When in the grab he has pulled the player out
const OPEN_TIME = 1.6
const KILL_TIME = 2.0
const BITE_TIME = 0.5 # When in the kill the player dies

const CAR_ROOM = 3.2 # How far from the middle of a car he has to be to walk around the end of it
const STUCK_TIME = 15.0
const TURN_SPEED = 4.0
const ANIMATION_WALK_SPEED = 0.6 # The walk animation fits this speed
const NETWORK_SMOOTHING = 10.0

@export var walk_speed : float = 0.9

var police_car : RigidBody3D
var own_door : StaticBody3D # The door in the police car next to his seat
var state : int = SIT
var _time : float = 0.0 # Seconds since the state changed
var _car : RigidBody3D # The car he is walking to
var _door : StaticBody3D # The door in that car he looks through
var _victim : CharacterBody3D
var _wall_time : float = 0.0 # Above 0 while he follows the side of something that is in the way
var _wall_direction : Vector3
var _stuck_time : float = 0.0 # Seconds since he got any closer to the door
var _closest : float = INF # The closest he has been to it

var network_position : Vector3 # The Synchronizer node sends these to everyone
var network_yaw : float

@onready var MODEL = $Police
@onready var OPENED_MODEL = $Police_Opened
@onready var ANIMATION = $Police/AnimationPlayer
@onready var OPENED_ANIMATION = $Police_Opened/AnimationPlayer
@onready var HAT = $Police/Armature/Skeleton3D/Hat
@onready var COLLISION = $CollisionShape3D

func _ready():
	change_state(SIT)

# The host calls this
func inspect(car : RigidBody3D):
	choose_car(car)
	change_state.rpc(GET_OUT)

# Runs for everyone, so they all see the same animation
@rpc("any_peer", "call_local")
func change_state(new_state : int):
	state = new_state
	_time = 0.0
	COLLISION.disabled = state in [SIT, GET_OUT, GET_IN]

	# He is split open while he kills
	var is_open = state in [OPEN, KILL]
	MODEL.visible = not is_open
	OPENED_MODEL.visible = is_open

	# The car door is open while he climbs through it
	var car_door = own_door.get_parent()
	police_car.open_doors.erase(car_door)
	if state in [GET_OUT, GET_IN]:
		police_car.open_doors.append(car_door)

	match state:
		SIT, GET_IN:
			ANIMATION.play("Sit_Drive" if own_door.is_in_group("Driver") else "Sit", DOOR_TIME)
		GET_OUT, STARE, WAIT_AT_HOME:
			ANIMATION.play("Idle", DOOR_TIME)
		WALK:
			ANIMATION.play("Walk", 0.5, walk_speed / ANIMATION_WALK_SPEED)
		LOOK:
			ANIMATION.play("Look", 0.3)
		GRAB:
			ANIMATION.play("Grab")
		OPEN:
			OPENED_MODEL.open() # His hat falls off
			HAT.hide()
		KILL:
			OPENED_ANIMATION.play("Grab", 0.2)

func _physics_process(delta: float) -> void:
	_time += delta
	if state in [SIT, GET_OUT, GET_IN]:
		climb()
	elif multiplayer.is_server():
		act(delta)
	else: # The position only comes 20 times a second, so he glides towards it
		global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		rotation.y = lerp_angle(rotation.y, network_yaw, NETWORK_SMOOTHING * delta)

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
	match state:
		WALK:
			if walk_to(get_outside(_door), delta):
				var is_home = _car == police_car and get_person() == null
				change_state.rpc(WAIT_AT_HOME if is_home else LOOK)
		LOOK:
			turn_to(_door.global_position, delta)
			if _time > LOOK_TIME:
				_victim = get_person()
				if _victim == null:
					change_state.rpc(STARE)
				elif is_at_door():
					change_state.rpc(GRAB)
				else: # They drove away while he looked
					go_home()
		STARE:
			turn_to(global_position * 2 - _car.global_position, delta * 0.3) # Slowly, and away from the car
			if _time > STARE_TIME:
				go_home()
		GRAB:
			if _time > PULL_TIME and _victim != null and _victim.driving:
				pull_out.rpc(_victim.get_path())
			if _time > GRAB_TIME:
				change_state.rpc(OPEN)
		OPEN:
			turn_to_victim(delta)
			if _time > OPEN_TIME:
				change_state.rpc(KILL)
		KILL:
			turn_to_victim(delta)
			if _time > BITE_TIME and _victim != null:
				kill.rpc(_victim.get_path())
				_victim = null
			if _time > KILL_TIME:
				go_home()
		WAIT_AT_HOME:
			if get_person() != null or not is_at_door(): # Someone took the car
				change_state.rpc(WALK)

func go_home():
	choose_car(police_car)
	change_state.rpc(WALK)

# ---- Doors and people ----

# They walk on each side of the car. If it points towards them, its left side is on their right
func choose_car(car : RigidBody3D):
	_car = car
	_closest = INF
	_stuck_time = 0.0
	var is_facing_us = car.global_basis.z.dot(police_car.global_basis.z) < 0
	for door in car.find_children("*", "StaticBody3D", true, false):
		if door.is_in_group("Chair") and door.is_in_group("Driver") == (own_door.is_in_group("Driver") != is_facing_us):
			_door = door

func get_outside(door : StaticBody3D) -> Vector3:
	return door.get_parent().get_node("out_of_car_pos").global_position

func is_at_door() -> bool:
	return global_position.distance_to(get_outside(_door)) < 1.5

# The player in the seat behind the door. The player nodes are named after their id
func get_person() -> CharacterBody3D:
	var id = _car.driver if _door.is_in_group("Driver") else _car.passenger
	return get_node_or_null("../Players/" + str(id))

# The player lands on the ground behind him
@rpc("any_peer", "call_local")
func pull_out(player_path : NodePath):
	var player = get_node(player_path)
	if not player.driving:
		return
	player.leave_car()
	player.global_position = global_position + global_basis.z * 1.5 + Vector3.UP * 0.5
	player.network_position = player.global_position
	player.fall_down(global_basis.z)

@rpc("any_peer", "call_local")
func kill(player_path : NodePath):
	var player = get_node(player_path)
	player.take_damage(player.MAX_HEALTH)

# ---- Walking ----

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

	way = get_way_around_car(goal) - global_position
	way.y = 0
	var direction = way.normalized()

	# If a tree is in the way, he follows the side of it for a while. Each of them goes around on his own side
	_wall_time -= delta
	if is_on_wall():
		_wall_time = 0.7
		_wall_direction = get_wall_normal().rotated(Vector3.UP, deg_to_rad(-80 if own_door.is_in_group("Driver") else 80))
		if _stuck_time > STUCK_TIME: # He can't find a way around it, so he walks right through it
			add_collision_exception_with(get_last_slide_collision().get_collider())
	if _wall_time > 0:
		direction = _wall_direction

	turn_to(global_position + direction, delta)
	velocity = direction * walk_speed + Vector3.UP * (velocity.y - 9.8 * delta)
	move_and_slide()
	return false

# If the door is on the other side of the car, he first walks to a corner of the car
func get_way_around_car(goal : Vector3) -> Vector3:
	var pos = _car.to_local(global_position) # x is how far he is to the side of the car, and z is how far behind it
	var side = sign(_car.to_local(goal).x)
	if pos.x * side > 1.2:
		return goal
	if abs(pos.z) < CAR_ROOM - 0.3: # He is next to the car, but on the wrong side
		side = sign(pos.x)
	return _car.to_global(Vector3(side * 1.6, 0, sign(pos.z) * CAR_ROOM))

func turn_to(point : Vector3, delta : float):
	var direction = global_position.direction_to(point)
	rotation = Vector3(0, lerp_angle(rotation.y, atan2(-direction.x, -direction.z), TURN_SPEED * delta), 0)

func turn_to_victim(delta : float):
	if _victim != null:
		turn_to(_victim.global_position, delta)
