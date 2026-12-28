extends "res://Scripts/Car/car.gd"

# The police car drives slowly along the roads with two dead policemen inside.
# When its light hits a car that someone drives, the battery in that car dies.
# Then the police car stops, and the policemen walk over to look inside.
# While they are out, everyone can take the police car. Then it is just a normal car.
# Only the host decides what the police do. Without a map there is no police, so the car is free to drive

const Policeman = preload("res://Scripts/Monsters/Policeman.gd")
const POLICE = -1 # The driver and passenger when the policemen sit there. Players always have an id above 0

@export_group("Police")
@export var map : Node3D
@export var policeman : PackedScene
@export var patrol_speed : float = 6.0 # Meters per second. Multiply by 3.6 to get km/h
@export var turn_speed : float = 3.0 # The speed in sharp turns
@export var light_range : float = 18.0 # How close a car has to be before its battery dies
@export var stop_distance : float = 10.0 # How close they park to the car they stopped
@export var wait_time : float = 3.0 # Seconds before the policemen get out
@export var lane : float = 1.6 # How far to the right of the middle of the road it drives
@export var look_ahead : float = 7.0 # It steers towards a point on the road this many meters in front of it

var _policemen = [] # Empty when there is no map
var _road : PackedVector2Array # The points along the road it is driving on
var _point : int = 0 # The point on the road it steers towards

var _target : RigidBody3D # The car they have stopped
var _turns : int = 0 # How many times it has turned around to get to that car
var _wait_timer : float = 0.0
var _stuck_time : float = 0.0 # Seconds it has tried to drive without moving
var _reverse_time : float = 0.0 # Seconds left of driving backwards
var _road_distance : float = 0.0 # How far it is from the middle of the road

# ---- Where it drives ----

func _ready():
	super() # Runs the same function in Vehicle.gd
	if map != null:
		add_policemen()

func start():
	if map != null:
		set_police_inside(true)
		find_road()
		for man in _policemen:
			man.get_node("Synchronizer").public_visibility = true # Now it can send to the others
	super()

# The road it is closest to. It drives the way the car already points
func find_road():
	var pos = get_flat_position(self)
	_road = map.get_closest_road(map.road_lines, pos)
	_point = map.get_closest_point(_road, pos)

	var forward = Vector2(-global_basis.z.x, -global_basis.z.z)
	var i = max(_point, 1)
	if forward.dot(_road[i] - _road[i - 1]) < 0:
		turn_around()

func turn_around():
	_road.reverse()
	_point = _road.size() - 1 - _point

# The roads are flat, like on a paper map
func get_flat_position(car : Node3D) -> Vector2:
	return Vector2(car.global_position.x, car.global_position.z)

# They are not inside the car's scene, because the player who drives the car controls everything in there
func add_policemen():
	for door in [DOOR_LEFT, DOOR_RIGHT]:
		var new_policeman = policeman.instantiate()
		new_policeman.name = "Policeman" + str(_policemen.size()) # It has to have the same name for everyone
		new_policeman.police_car = self
		new_policeman.own_door = door.get_node("StaticBody3D")
		_policemen.append(new_policeman)
		get_parent().add_child.call_deferred(new_policeman) # The forest is still busy with adding its own nodes

@rpc("any_peer", "call_local")
func set_police_inside(inside : bool):
	driver = POLICE if inside else 0
	passenger = POLICE if inside else 0
	if inside:
		control_from(1) # The last player who drove it may still have control

func _physics_process(delta: float) -> void:
	super(delta)
	if not multiplayer.is_server() or map == null:
		return

	if driver == POLICE:
		if _target == null:
			look_for_cars()
		elif linear_velocity.length() < 0.5 and handbrake_locked:
			_wait_timer += delta
			if _wait_timer > wait_time:
				let_policemen_out()
	elif are_policemen_home():
		set_police_inside.rpc(true)
		find_road()
		for man in _policemen:
			man.change_state.rpc(Policeman.GET_IN)

func look_for_cars():
	for car in get_tree().get_nodes_in_group("Car"):
		if car.driver > 0 and global_position.distance_to(car.global_position) < light_range:
			_target = car
			_turns = 0
			_wait_timer = 0.0
			kill_battery.rpc(car.get_path())
			return

@rpc("any_peer", "call_local")
func kill_battery(car_path : NodePath):
	get_node(car_path).PARTS.kill_battery()

func let_policemen_out():
	set_police_inside.rpc(false)
	for man in _policemen:
		man.inspect(_target)
	_target = null

# They wait for each other outside, and get in at the same time
func are_policemen_home() -> bool:
	if driver != 0 or passenger != 0:
		return false
	for man in _policemen:
		if man.state != Policeman.WAIT_AT_HOME:
			return false
	return true

# ---- How it drives ----

# The policemen press the same pedals as a player does
func get_input():
	if driver != POLICE:
		super()
		return

	throttle = 0.0
	brake = 0.0
	handbrake_held = false
	if is_stopping():
		steering_input = 0.0
		brake = 1.0 if speed > 1.0 else 0.0
		if speed < 1.0 and not handbrake_locked:
			lock_handbrake.rpc(true)
		return
	if _policemen[0].state != Policeman.SIT: # They are still getting in
		return
	if handbrake_locked:
		lock_handbrake.rpc(false)

	find_next_point()
	var goal = to_local(get_road_goal())
	var angle = atan2(-goal.x, -goal.z) # More than 0 is to the left
	steering_input = clamp(angle * 2, -1, 1)
	var wanted_speed = turn_speed if abs(angle) > 0.5 else patrol_speed

	choose_direction(angle)
	if _reverse_time > 0:
		steering_input *= -1
		if gear == -1:
			throttle = clamp(turn_speed + speed, 0, 1) * 0.5
		else:
			brake = 1.0 # Changes to reverse
	elif gear == -1:
		brake = 1.0 # Changes back to first gear
	else:
		throttle = clamp((wanted_speed - speed) * 0.3, 0, 0.4)
		brake = clamp((speed - wanted_speed - 1) * 0.2, 0, 1)

# It stops when it is close to the car, and the car has stopped too
func is_stopping() -> bool:
	if _target == null:
		return false
	if handbrake_locked or _turns > 1: # It can't get any closer on the road
		return true
	var distance = global_position.distance_to(_target.global_position)
	return distance < stop_distance and _target.linear_velocity.length() < 2.0

func find_next_point():
	if _target != null:
		turn_to_target()
	while get_flat_position(self).distance_to(_road[_point]) < look_ahead:
		_point += 1
		if _point == _road.size():
			choose_next_road()
			return

# The car they stopped can roll past them, and stand still far behind them.
# The points on the road are 1 meter apart, so the numbers tell how far behind it is
func turn_to_target():
	var target_point = map.get_closest_point(_road, get_flat_position(_target))
	if target_point < _point - look_ahead - stop_distance:
		turn_around()
		_turns += 1

# A random road, or the one that goes to the car they stopped
func choose_next_road():
	var next_roads = map.get_next_roads(_road)
	_road = next_roads.pick_random()
	_point = 0
	if _target != null:
		_road = map.get_closest_road(next_roads, get_flat_position(_target))

# The place on the ground it steers towards. It moves to the other side of the road if a car is in the way
func get_road_goal() -> Vector3:
	var i = min(_point, _road.size() - 2)
	var right = -_road[i].direction_to(_road[i + 1]).orthogonal()
	var side = lane
	for car in get_tree().get_nodes_in_group("Car"):
		var offset = get_flat_position(car) - _road[_point]
		var car_side = offset.dot(right)
		if car != self and offset.length() < 8 and abs(car_side - lane) < 3:
			side = car_side - 3 if car_side > 0 else car_side + 3
	var goal = _road[_point] + right * side
	return Vector3(goal.x, global_position.y, goal.y)

# To turn around on the narrow road, it drives back and forth between the edges.
# It also drives backwards for a while if something is in the way
func choose_direction(angle : float):
	var delta = get_physics_process_delta_time()
	_reverse_time -= delta
	_stuck_time = _stuck_time + delta if abs(speed) < 0.3 else 0.0

	var pos = get_flat_position(self)
	var road_distance = pos.distance_to(_road[map.get_closest_point(_road, pos)])
	var is_leaving_road = abs(angle) > 1.0 and road_distance > 2.5 and road_distance > _road_distance and abs(speed) > 0.3
	_road_distance = road_distance

	if _reverse_time <= 0 and (_stuck_time > 2.0 or (is_leaving_road and speed > 0)):
		_reverse_time = 3.0
		_stuck_time = 0.0
	elif _reverse_time > 0 and is_leaving_road and speed < 0:
		_reverse_time = 0.0
