extends "res://Scripts/Car/car.gd"

# The police car drives slowly along the roads with two dead policemen inside.
# When it gets close to a car that is turned on, it charges an EMP for 2 seconds. Then a ring of light kills the battery in the car.
# If you turn off the engine, the wipers and all the lights in the book before the ring reaches you, they drive past you.
# Then they drive to it, and walk over to look inside. Policeman.gd is what they do on foot.
# If the ring hits nobody, they chase the car they tried to hit. When they are close, they use the EMP again.
# They give up after 30 seconds, when they crash, or if you turn everything off.
# If you jump out of your car, they drive to you instead, and get out and run after you.
# If they see a player walking on the road in front of them, they stop, get out and run after them.
# While they are out, everyone can take the police car. Then it is just a normal car, and they walk along the road instead.
# When no player is close enough to see them, they are put back in the car, so they never get stuck somewhere.
# If it is stolen, they are put next to each other on the road instead. If the car gets stuck, it is moved to the road.
# If the bat takes the car, they come along. On the scrap pile they get out and look for players, and guard the car.
# They don't drive it away from there. It is moved to the road when no player is close enough to see it.
# Only the host decides what the police do. Without a map there is no police, so the car is free to drive

const Policeman = preload("res://Scripts/Monsters/Policeman.gd")
const POLICE = -1 # The driver and passenger when the policemen sit there. Players always have an id above 0

@export_group("Police")
@export var map : Node3D
@export var policeman : PackedScene
@export var patrol_speed : float = 6.0 # Meters per second. Multiply by 3.6 to get km/h
@export var turn_speed : float = 3.0 # The speed in sharp turns
@export var light_range : float = 25.0 # How close a car has to be before its battery dies. The ring stops here
@export var emp_brake : float = 4.0 # How fast a dead car stops, in m/s each second. Otherwise it could roll away down a hill
@export var stop_distance : float = 10.0 # How close they park to the car they stopped
@export var wait_time : float = 3.0 # Seconds before the policemen get out
@export var walker_range : float = 25.0 # How far away they can see a player who walks on the road
@export var lane : float = 1.6 # How far to the right of the middle of the road it drives
@export var foot_view : float = 20.0 # On foot, they inspect every car that stands still and is closer than this
@export var look_ahead : float = 7.0 # It steers towards a point on the road this many meters in front of it
@export var give_up_time : float = 20.0 # If it hasn't moved 5 meters after this many seconds, it is moved to the road
@export var sight_range : float = 80.0 # The fog hides everything further away than this

@export_group("Chase")
@export var chase_time : float = 30.0
@export var chase_speed : float = 20.0 # The highest speed. 20 is 72 km/h
@export var chase_distance : float = 7.0 # They try to stay this many meters behind the car
@export var chase_stop_range : float = 15.0 # How close to you they stop, if you have jumped out of your car
@export var chase_emp_range : float = 12.0 # How close they have to be before they use the EMP again
@export var rest_time : float = 10.0 # Seconds after they give up before they can use the EMP again

var _policemen = [] # Empty when there is no map
var _road : PackedVector2Array # The points along the road it is driving on
var _point : int = 0 # The point on the road it steers towards

var target : RigidBody3D # The car the EMP killed. They have it until they sit in the police car again
var walker : CharacterBody3D # The player on the road they stop for
var chased : RigidBody3D # The car they chase
var _suspect : RigidBody3D # The car they charged the EMP for. They chase it if the ring hits nobody
var _chased_player : CharacterBody3D # The last one who drove that car
var _trail : PackedVector2Array # Everywhere that car has been since then, so they can follow it
var _chase_timer : float = -INF # Seconds left of the chase. Below 0 they rest
var is_stolen : bool = false # The policemen are on foot until they find it again
var is_dumped : bool = false # The bat dropped it on the scrap pile
var _inspected = [] # The cars they have been at since it was stolen
var _wait_timer : float = 0.0
var _stuck_time : float = 0.0 # Seconds it has tried to drive without moving
var _reverse_time : float = 0.0 # Seconds left of driving backwards
var _still_position : Vector3 # Where it was the last time it had moved 5 meters
var _give_up_timer : float = 0.0 # Seconds since then
var _car_room : float = 4.0 # How far to the side of other cars it drives. It grows each time it gets stuck
var _road_distance : float = 0.0 # How far it is from the middle of the road

@onready var SIREN = $Siren
@onready var EMP = $EMP # How it looks and sounds
@onready var MAP_MARKER = $MapMarker

# ---- Where it drives ----

func _ready():
	super() # Runs the same function in Vehicle.gd
	MAP_MARKER.view_distance = light_range
	switches["Siren light"] = true
	switches["Siren sound"] = false
	SIREN.finished.connect(siren_finished)
	$Damage.crash.connect(chase_crash)
	if map != null:
		add_to_group("Police")

func start():
	if map != null:
		add_policemen()
		set_police_inside(true)
		find_road(self)
		for man in _policemen:
			man.get_node("Synchronizer").public_visibility = true # Now it can send to the others
	super()

# The closest road. They follow it the way they already point. The walker is this car, or a policeman on foot
func find_road(walker : Node3D):
	var pos = get_flat_position(walker)
	_road = map.get_closest_road(map.road_lines, pos)
	_point = map.get_closest_point(_road, pos)

	var forward = Vector2(-walker.global_basis.z.x, -walker.global_basis.z.z)
	var i = max(_point, 1)
	if forward.dot(_road[i] - _road[i - 1]) < 0:
		turn_around()

func turn_around():
	_road.reverse()
	_point = _road.size() - 1 - _point

# The roads are flat, like on a paper map
func get_flat_position(node : Node3D) -> Vector2:
	return Vector2(node.global_position.x, node.global_position.z)

# They are not inside the car's scene, because the player who drives the car controls everything in there
func add_policemen():
	for door in [DOOR_LEFT, DOOR_RIGHT]:
		var new_policeman = policeman.instantiate()
		new_policeman.name = name + " Policeman" + str(_policemen.size()) # It has to have the same name for everyone
		new_policeman.police_car = self
		new_policeman.own_door = door.get_node("StaticBody3D")
		_policemen.append(new_policeman)
		get_parent().add_child(new_policeman)

@rpc("any_peer", "call_local")
func set_police_inside(inside : bool):
	driver = POLICE if inside else 0
	passenger = POLICE if inside else 0
	switches["Engine"] = inside
	is_unbreakable = false
	set_collision_mask_value(9, inside) # The invisible wall in Don's gate. The players can drive through it
	if inside:
		target = null
		walker = null
		PARTS.battery_is_dead = false # Another police car may have killed it
		switches["Lights"] = true
		switches["Siren light"] = true
		switches["Open hood"] = false
		switches["Open trunk"] = false
		control_from(1) # The last player who drove it may still have control

# The bat takes it. It turns off everything they were doing
func get_carried(bat : CharacterBody3D):
	super(bat)
	if driver == POLICE:
		EMP.stop()
		target = null
		walker = null
		chased = null
		_suspect = null
		is_unbreakable = false
		switches["Siren light"] = false
		switches["Siren sound"] = false

func get_dumped():
	super()
	is_dumped = map != null
	_wait_timer = 0.0

func _physics_process(delta: float) -> void:
	super(delta)
	siren_sound()
	MAP_MARKER.visible = driver == POLICE # It is only an enemy when the policemen are in it
	if driver == POLICE:
		MAP_MARKER.text = _policemen[0].get_state_text()
	if target != null and not target.engine_works():
		brake_target(delta)
	if not multiplayer.is_server() or map == null or carried_by != null:
		return

	if driver == POLICE and is_dumped: # First it has to land
		_wait_timer += delta
		if _wait_timer > wait_time:
			let_policemen_out()
		return

	if driver == POLICE:
		_chase_timer -= delta
		if chased != null:
			chase()
		if EMP.is_spreading():
			kill_cars()
		elif walker != null:
			if linear_velocity.length() < 0.5 and handbrake_locked:
				let_policemen_out()
		elif target == null and chased == null:
			look_for_cars()
			look_for_walkers()
		elif target != null and linear_velocity.length() < 0.5 and handbrake_locked:
			_wait_timer += delta
			if _wait_timer > wait_time:
				let_policemen_out()
		return

	if driver != 0 or passenger != 0:
		is_stolen = true
		is_dumped = false
	if are_policemen(Policeman.ON_FOOT):
		walk_along_road()
	elif is_stolen and is_out_of_sight(_policemen):
		find_road(_policemen[0])
		_policemen[0].global_position = map.get_ground_point(get_flat_goal(-1.0))
		_policemen[1].global_position = map.get_ground_point(get_flat_goal(1.0))
		walk_on()
	elif not is_stolen and is_out_of_sight(_policemen + [self]):
		if is_dumped:
			is_dumped = false
			move_to_road()
		drive_on(Policeman.SIT)
	elif are_policemen(Policeman.WAIT) and is_stolen:
		find_road(_policemen[0])
		walk_on()
	elif are_policemen(Policeman.WAIT) and not is_dumped:
		drive_on(Policeman.GET_IN)

# They get in, or already sit there
func drive_on(state : int):
	set_police_inside.rpc(true)
	find_road(self)
	_inspected.clear()
	for man in _policemen:
		man.change_state.rpc(state)

# Along the road, next to each other
func walk_on():
	for man in _policemen:
		man.change_state.rpc(Policeman.ON_FOOT)

# Every player is too far away to see them
func is_out_of_sight(nodes : Array) -> bool:
	for node in nodes:
		if can_be_seen(node.global_position):
			return false
	return true

func can_be_seen(place : Vector3) -> bool:
	for player in map.get_node("../Players").get_children():
		if player is CharacterBody3D and player.global_position.distance_to(place) < sight_range:
			return true
	return false

func look_for_cars():
	if _suspect != null:
		add_to_trail(_suspect)
		remember_driver(_suspect)
	if EMP.is_charging():
		return
	if _suspect != null: # The ring didn't hit anyone
		if is_turned_on(_suspect):
			start_chase.rpc(_suspect.get_path())
			_road = _trail
			_point = map.get_closest_point(_road, get_flat_position(self))
		_suspect = null
		return
	if EMP.is_quiet() or _chase_timer > -rest_time:
		return
	is_unbreakable = false
	for car in get_tree().get_nodes_in_group("Car"):
		if can_hit(car):
			_suspect = car
			_chased_player = null
			start_trail()
			start_emp.rpc()
			return

# Players on foot or on rollerblades. They have to be on the road, and in front of the police car
func look_for_walkers():
	if _suspect != null or _policemen[0].state != Policeman.SIT:
		return
	for player in map.get_node("../Players").get_children():
		if not player is CharacterBody3D or player.driving or player.is_down or player.caught_by != null:
			continue
		var pos = player.global_position
		var is_near = global_position.distance_to(pos) < walker_range and to_local(pos).z < 0
		if is_near and map.is_on_road(get_flat_position(player)) and not map.is_at_garage(pos):
			if not _policemen[0].is_blocked(player.CAMERA.global_position, 1.2, self): # Trees and cars can hide them
				stop_for.rpc(player.get_path())
				return

# Runs for everyone
@rpc("any_peer", "call_local")
func stop_for(player_path : NodePath):
	walker = get_node(player_path)
	if EMP.is_charging():
		EMP.stop()

# The ring kills every car it reaches. They drive to the first one
func kill_cars():
	for car in get_tree().get_nodes_in_group("Car"):
		var distance = EMP.RING.global_position.distance_to(car.global_position)
		if distance < EMP.get_radius() and is_turned_on(car) and not has_other_police(car):
			_wait_timer = 0.0
			_suspect = null
			if has_jumped_out():
				stop_for_chased_player()
			elif chased != null:
				stop_chase.rpc()
			kill_car.rpc(car.get_path())

# First they follow the road to the car, and from there they drive the same way as it does
func start_trail():
	var car_point = map.get_closest_point(_road, get_flat_position(_suspect))
	_trail = [get_flat_position(self)]
	if car_point > _point: # It is in front of them
		_trail.append_array(_road.slice(_point, car_point))
	_trail.append(get_flat_position(_suspect))

# A new point for each meter it drives
func add_to_trail(node : Node3D):
	if get_flat_position(node).distance_to(_trail[-1]) > 1.0:
		_trail.append(get_flat_position(node))
	if chased != null:
		_road = _trail

# It is close enough to charge the EMP
func can_hit(car : RigidBody3D) -> bool:
	return is_turned_on(car) and not has_other_police(car) and global_position.distance_to(car.global_position) < light_range

# It doesn't matter if someone sits in it. The police cars leave each other alone, unless a player has stolen one.
# They also leave every car at Don's Place alone
func is_turned_on(car : RigidBody3D) -> bool:
	if car.is_in_group("Police") and car.driver <= 0:
		return false
	if map.is_at_garage(car.global_position):
		return false
	return car.is_on("Engine") or car.is_on("Wiper") or car.has_light_on()

# Another police car has already stopped it
func has_other_police(car : RigidBody3D) -> bool:
	for police in get_tree().get_nodes_in_group("Police"):
		if police != self and police.target == car:
			return true
	return false

# Runs for everyone
@rpc("any_peer", "call_local")
func start_emp():
	EMP.start()
	switches["Siren sound"] = true

# Runs for everyone
@rpc("any_peer", "call_local")
func kill_car(car_path : NodePath):
	var car = get_node(car_path)
	car.PARTS.kill_battery()
	if target == null:
		target = car
	switches["Siren sound"] = true

# If the ring misses, they try again when it is ready. The player can still get away if they drive fast
func chase():
	remember_driver(chased)
	if has_jumped_out():
		chase_player()
		return
	add_to_trail(chased)
	var distance = global_position.distance_to(chased.global_position)
	if _chase_timer < 0 or not is_turned_on(chased): # They drive past a dark car
		stop_chase.rpc()
	elif distance < chase_emp_range and not EMP.is_charging() and not EMP.is_quiet():
		start_emp.rpc()

func remember_driver(car : RigidBody3D):
	var player = map.get_node("../Players").get_node_or_null(str(car.driver))
	if player != null:
		_chased_player = player

# Nobody drives the car they chase, but the one who did is still around
func has_jumped_out() -> bool:
	if chased == null or chased.driver != 0 or not is_instance_valid(_chased_player):
		return false
	return not _chased_player.is_dead and not map.is_at_garage(_chased_player.global_position)

# They follow the player along the road. If the player runs into the forest, they stop where that happened
func chase_player():
	if map.is_on_road(get_flat_position(_chased_player)):
		add_to_trail(_chased_player)
	var is_near = global_position.distance_to(_chased_player.global_position) < chase_stop_range
	if is_near or get_flat_position(self).distance_to(_trail[-1]) < stop_distance:
		stop_for_chased_player()
	elif _chase_timer < 0:
		stop_chase.rpc()

func stop_for_chased_player():
	stop_chase.rpc()
	stop_for.rpc(_chased_player.get_path())

# Runs for everyone
@rpc("any_peer", "call_local")
func start_chase(car_path : NodePath):
	chased = get_node(car_path)
	_chase_timer = chase_time
	is_unbreakable = true
	switches["Siren sound"] = true

# Runs for everyone
@rpc("any_peer", "call_local")
func stop_chase():
	chased = null
	_chase_timer = 0.0
	switches["Siren sound"] = false
	if multiplayer.is_server():
		find_road(self)

# The Damage node calls this every time the car crashes
func chase_crash(_crash_speed : float):
	if not multiplayer.is_server():
		return
	if has_jumped_out():
		stop_for_chased_player()
	elif chased != null:
		stop_chase.rpc()

# It is quiet for a moment after the blast. If they hit a car, the siren starts again after that
func siren_sound():
	var is_quiet = EMP.is_quiet()
	if is_quiet and not EMP.is_spreading() and target == null and chased == null:
		switches["Siren sound"] = false

	SIREN.pitch_scale = EMP.get_siren_pitch()
	if is_on("Siren sound") and not is_quiet and not SIREN.playing:
		SIREN.play()
	elif (is_quiet or not is_on("Siren sound")) and SIREN.playing:
		SIREN.stop()

# The sound is 15 seconds long. It starts again if a player drives, and else the siren turns off by itself
func siren_finished():
	if driver <= 0 and chased == null:
		switches["Siren sound"] = false

# Only the computer that moves the dead car can slow it down
func brake_target(delta : float):
	if target.is_multiplayer_authority():
		var velocity = target.linear_velocity
		target.linear_velocity = velocity.move_toward(Vector3(0, velocity.y, 0), emp_brake * delta)

func let_policemen_out():
	set_police_inside.rpc(false)
	for man in _policemen:
		man.inspect(self if target == null else target)
	if target != null:
		_inspected.append(target)

# They wait for each other, so they always do the next thing together
func are_policemen(state : int) -> bool:
	for man in _policemen:
		if man.state != state:
			return false
	return true

# ---- When it is stolen ----

# They look for cars that stand still. If it is their own car and it is empty, they take it back
func walk_along_road():
	target = null
	for car in get_tree().get_nodes_in_group("Car"):
		var is_empty = car.driver <= 0 and car.passenger <= 0 # The policemen are -1
		var distance = _policemen[0].global_position.distance_to(car.global_position)
		if distance > foot_view or car.linear_velocity.length() > 1.0 or has_other_police(car) or map.is_at_garage(car.global_position):
			continue
		if is_empty and (car in _inspected or (car != self and car.is_in_group("Police"))):
			continue

		if car == self and is_empty:
			is_stolen = false
		elif car != self:
			_inspected.append(car)
		for man in _policemen:
			if is_stolen:
				man.walk_to_car(car)
			else:
				man.go_home()
		return
	find_next_point(_policemen[0], 3.0)

# They walk next to each other. The side is how far to the right of the middle of the road
func get_foot_goal(side : float) -> Vector3:
	var goal = get_flat_goal(side)
	return Vector3(goal.x, 0, goal.y)

func get_flat_goal(side : float) -> Vector2:
	var i = min(_point, _road.size() - 2)
	var right = -_road[i].direction_to(_road[i + 1]).orthogonal()
	return _road[_point] + right * side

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
	check_if_stuck()

	find_next_point(self, look_ahead)
	var goal = to_local(get_road_goal())
	var angle = atan2(-goal.x, -goal.z) # More than 0 is to the left
	steering_input = clamp(angle * 2, -1, 1)
	var wanted_speed = turn_speed if abs(angle) > 0.5 else patrol_speed
	var max_throttle = 0.4
	if chased != null:
		wanted_speed = get_chase_speed()
		max_throttle = 1.0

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
		throttle = clamp((wanted_speed - speed) * 0.3, 0, max_throttle)
		brake = clamp((speed - wanted_speed - 1) * 0.2, 0, 1)

# It drives as fast as the car it chases, and faster when it is far behind. It slows down before a turn
func get_chase_speed() -> float:
	var goal_node = _chased_player if has_jumped_out() else chased
	var distance = global_position.distance_to(goal_node.global_position)
	var wanted_speed = chased.linear_velocity.length() + (distance - chase_distance) * 0.5
	var point = _road[min(_point + int(speed), _road.size() - 1)] # Where it is about a second later
	var goal = to_local(Vector3(point.x, global_position.y, point.y))
	var turn = abs(atan2(-goal.x, -goal.z))
	return clamp(wanted_speed, 0, lerp(chase_speed, turn_speed, min(turn, 1.0)))

# It waits until the dead car stands still. Then it stops close to it, or at the closest place on the road
func is_stopping() -> bool:
	if walker != null or is_dumped:
		return true
	if target == null:
		return false
	if handbrake_locked:
		return true
	if target.linear_velocity.length() > 1.0:
		return false
	return global_position.distance_to(target.global_position) < stop_distance or get_meters_past_target() > 0

# The points on the road are 1 meter apart, so the numbers tell how far it has driven past the car. Less than 0 is before it
func get_meters_past_target() -> float:
	return _point - look_ahead - map.get_closest_point(_road, get_flat_position(target))

func find_next_point(walker : Node3D, distance : float):
	if target != null and get_meters_past_target() > stop_distance: # It rolled past them, and is far behind now
		turn_around()
	while get_flat_position(walker).distance_to(_road[_point]) < distance:
		_point += 1
		if _point == _road.size() and chased != null: # They have reached the car
			_point -= 1
			return
		if _point == _road.size():
			choose_next_road()
			return

# A random road, or the one that goes to the car they stopped.
# If there is more than one police car, they choose a road without another police car on it
func choose_next_road():
	var next_roads = map.get_next_roads(_road)
	var free_roads = next_roads.filter(is_road_free)
	_road = next_roads.pick_random() if free_roads.is_empty() else free_roads.pick_random()
	_point = 0
	_car_room = 4.0
	if target != null:
		_road = map.get_closest_road(next_roads, get_flat_position(target))

func is_road_free(road : PackedVector2Array) -> bool:
	for police in get_tree().get_nodes_in_group("Police"):
		var pos = get_flat_position(police)
		if police != self and pos.distance_to(road[map.get_closest_point(road, pos)]) < 10:
			return false
	return true

# The place on the ground it steers towards. It moves to the other side of the road if a car is in the way
func get_road_goal() -> Vector3:
	var i = min(_point, _road.size() - 2)
	var right = -_road[i].direction_to(_road[i + 1]).orthogonal()
	var side = lane if chased == null else 0.0
	for car in get_tree().get_nodes_in_group("Car"):
		var offset = get_flat_position(car) - _road[_point]
		var car_side = offset.dot(right)
		if car != self and car != chased and offset.length() < 8 and abs(car_side - side) < 3:
			side = car_side - _car_room if car_side > 0 else car_side + _car_room
	var goal = _road[_point] + right * side
	return Vector3(goal.x, global_position.y, goal.y)

# This only runs while it tries to drive, so it can stand still for as long as it wants
func check_if_stuck():
	_give_up_timer += get_physics_process_delta_time()
	if global_position.distance_to(_still_position) > 5:
		_still_position = global_position
		_give_up_timer = 0.0
	elif _give_up_timer > give_up_time and chased == null and not can_be_seen(global_position):
		_give_up_timer = 0.0
		move_to_road()

# The closest place further along the road, without other cars and where no player can see it
func move_to_road():
	find_road(self)
	var start = _point
	for i in _road.size() - 1:
		_point = (start + i) % (_road.size() - 1) # After the end of the road, it looks from the beginning
		var place = map.get_ground_point(get_flat_goal(lane))
		if is_place_free(place) and not can_be_seen(place):
			_point += 1
			var front = map.get_ground_point(get_flat_goal(lane))
			global_transform = Transform3D(Basis.looking_at(front - place), place + Vector3.UP * 0.5)
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			return

func is_place_free(place : Vector3) -> bool:
	for car in get_tree().get_nodes_in_group("Car"):
		if car != self and car.global_position.distance_to(place) < 10:
			return false
	return true

# To turn around on the narrow road, it drives back and forth between the edges.
# It also drives backwards for a while if something is in the way.
# _reverse_time keeps counting below 0. It always drives at least a second in each direction, so it gets somewhere
func choose_direction(angle : float):
	var delta = get_physics_process_delta_time()
	_reverse_time -= delta
	_stuck_time = _stuck_time + delta if abs(speed) < 0.3 else 0.0

	var pos = get_flat_position(self)
	var road_distance = pos.distance_to(_road[map.get_closest_point(_road, pos)])
	var is_leaving_road = abs(angle) > 1.0 and road_distance > 2.5 and road_distance > _road_distance and abs(speed) > 0.3
	_road_distance = road_distance

	if _reverse_time <= 0 and (_stuck_time > 2.0 or (is_leaving_road and speed > 0 and _reverse_time < -1)):
		if _stuck_time > 2.0:
			_car_room = min(_car_room + 1, 7.0)
		_reverse_time = 3.0
		_stuck_time = 0.0
	elif _reverse_time < 2 and _reverse_time > 0 and is_leaving_road and speed < 0:
		_reverse_time = 0.0
