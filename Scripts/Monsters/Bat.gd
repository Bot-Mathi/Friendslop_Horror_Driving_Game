extends CharacterBody3D

# A giant bat. It lives in BatNest.tscn, close to its scrap pile. Bat Count on the BatNests node decides how many there are.
# This is what it does:
# 1: SLEEP. It hangs in its tree. Every sound from the players fills its noise meter, and it opens its eyes more and more.
#    When it is quiet, the meter slowly gets empty again. The police don't wake it, because it only cares about noise from players
# 2: SCREAM. The meter is full. It unfolds its wings and screams, so you have some seconds to get away
# 3: TAKE_OFF. It hunts the player who made the last noise
# 4: HUNT. It flies in circles above the player, and waits for the next swoop
# 5: SWOOP. It dives towards the player. If there is a tree between them, it gives up and flies up again
# 6: CLAW. It can't turn anymore, so you can sprint away from it
# 7: STEAL. The player is in a vehicle or close to one, and it likes metal more than players. It takes the vehicle that is closest to
#    the bat itself, so you can drive past another one and let it take that instead. It also takes a police car with policemen in it
# 8: CARRY. It flies home with the vehicle. The people inside come along, but they can jump out
# 9: DROP. It drops the vehicle on the scrap pile
# 10: RETURN and LAND. It flies back to its branch and falls asleep
# It leaves everyone at Don's Place alone. The host decides everything, and change_state tells the others

enum {SLEEP, SCREAM, TAKE_OFF, HUNT, SWOOP, CLAW, STEAL, CARRY, DROP, RETURN, LAND}

# The text next to it on the minimap
const TEXTS = {
	SLEEP: "1: Sleeping",
	SCREAM: "2: Screaming",
	TAKE_OFF: "3: Taking off",
	HUNT: "4: Hunting a player",
	SWOOP: "5: Swooping",
	CLAW: "6: Clawing",
	STEAL: "7: Stealing a vehicle",
	CARRY: "8: Flying home with it",
	DROP: "9: Dropping it on the pile",
	RETURN: "10: Flying back to its tree",
	LAND: "10: Landing",
}

const SCREAM_TIME = 5.5 # The animations fit these times. The mouth is wide open from 2.5 to 4.7
const TAKE_OFF_TIME = 1.6
const CLAW_HIT_TIME = 0.6
const CLAW_TIME = 1.2
const LANDING = Vector3(0, -4, -3) # It lands from this place, seen from where it hangs. The take off ends about here too
const ACCELERATION = 25.0
const DIVE_ACCELERATION = 60.0 # When it dives, it has to turn faster
const TURN_SPEED = 4.0
const MAX_TILT = 45.0 # How many degrees it points up or down
const CARRY_TILT = 10.0 # The same with a vehicle under it
const NETWORK_SMOOTHING = 10.0

@export_group("Noise")
# The numbers below are how many meters away it can hear each thing. They also decide how fast the meter fills up.
# Each second, it gets the meters that are left. The horn 20 meters away gives 70 - 20 = 50
@export var full_meter : float = 120.0 # It wakes up when the meter gets here
@export var calm_time : float = 120.0 # Seconds of silence before a full meter is empty
@export var rest_time : float = 10.0 # It doesn't hear anything for this many seconds after it has landed
@export var horn_noise : float = 70.0 # The siren on the police car is just as loud
@export var crash_noise : float = 60.0
@export var engine_noise : float = 35.0 # With full throttle
@export var idle_noise : float = 30.0 # An engine that is on, without throttle
@export var engine_fill : float = 0.7 # An engine is not as sharp as a horn, so it only fills the meter this much. 1 is as fast as the other sounds
@export var idle_fill : float = 0.4 # The same without throttle
@export var sprint_noise : float = 20.0 # Also when you go fast on the rollerblades
@export var walk_noise : float = 13.0 # When you crouch, it can't hear you
@export var sprint_speed : float = 5.0 # Faster than this counts as sprinting. Walking is 3.5
@export var crash_echo : float = 1.0 # It hears a crash for this many seconds

@export_group("Hunting")
@export var damage : float = 25.0 # HP for each hit
@export var reach : float = 2.5 # How close the claws have to be to hit you
@export var flight_height : float = 20.0 # Meters above the ground
@export var circle_size : float = 14.0 # How far to the side of the player it flies
@export var fly_speed : float = 6.0
@export var swoop_speed : float = 9.0
@export var swoop_wait : float = 6.0 # Seconds between each time it swoops
@export var lose_distance : float = 90.0 # Get further away than this, and it gives up
@export var lose_time : float = 25.0 # The same if you have been quiet for this many seconds

@export_group("Stealing")
@export var steal_distance : float = 6.0 # How close to a vehicle the player has to be
@export var steal_speed : float = 12.0 # A car that drives faster than this gets away (43 km/h)
@export var carry_speed : float = 4.5
@export var pile_size : float = 9.0 # It only takes a vehicle this close to the middle of the pile if a player drives it

signal clawed(player : CharacterBody3D) # Recorder.gd gives points for these. Only the host sends them
signal stole(vehicle : RigidBody3D)

var state : int = SLEEP
var anger : float = 0.0 # How full the noise meter is. 0 is empty, and 1 is full. The Synchronizer node sends it to everyone
var _time : float = 0.0 # Seconds since the state changed
var _victim : CharacterBody3D # The player it hunts
var _quiet_time : float = 0.0 # Seconds since it heard them
var _circle : float = 0.0 # Where in the circle above the player it is
var _goal : Vector3 # The place its claws will hit
var _has_hit : bool = false # It has used its claws in this swoop
var _start : Transform3D # Where it was when it started to land
var _car : RigidBody3D # The vehicle it steals or carries
var _car_spot : Marker3D # Where on the pile it drops it
var _crashes = {} # Seconds left where it can hear the crash of each vehicle

var network_position : Vector3 # The Synchronizer node sends these to everyone
var network_rotation : Quaternion

@onready var ANIMATION = $Bat/AnimationPlayer
@onready var MAP_MARKER = $MapMarker
@onready var SOUNDS = $BatSounds
@onready var NEST = get_parent()
@onready var HANG_SPOT = $"../HangSpot"
@onready var CAR_SPOTS = $"../CarSpots"
@onready var MAP = NEST.get_parent().map
@onready var PLAYERS = MAP.get_node("../Players")

func _ready():
	top_level = true # Its rotation doesn't depend on which way the scrap pile is turned
	MAP_MARKER.view_distance = engine_noise
	change_state(SLEEP)
	set_physics_process(false) # It waits until everyone is here
	Network.everyone_loaded.connect(start)

func start():
	send_place()
	$Synchronizer.public_visibility = true # Now it can send to the others
	for car in get_tree().get_nodes_in_group("Car"):
		car.get_node("Damage").crash.connect(hear_crash.bind(car))
	set_physics_process(true)

# Runs for everyone, so they all see the same animation
@rpc("call_local")
func change_state(new_state : int):
	state = new_state
	_time = 0.0
	MAP_MARKER.text = TEXTS[state]
	SOUNDS.change_state(state)
	$Synchronizer.replication_interval = 0.2 if state == SLEEP else 0.05 # It only sends how angry it is while it sleeps
	match state:
		SCREAM:
			ANIMATION.play("Scream", 0.1)
		TAKE_OFF:
			ANIMATION.play("Take_Off", 0.1)
		HUNT:
			ANIMATION.play("Fly", 0.5)
			_circle = atan2(global_position.x - _victim.global_position.x, global_position.z - _victim.global_position.z) if _victim != null else 0.0
		SWOOP, STEAL, RETURN:
			ANIMATION.play("Fly", 0.5)
		CLAW:
			ANIMATION.play("Claw", 0.1)
			_has_hit = false
		CARRY:
			ANIMATION.play("Carry", 0.2)
		LAND:
			ANIMATION.play("Take_Off", 0.3, -1.0, true) # Backwards
			_start = global_transform

func _physics_process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_victim): # The player left the game
		_victim = null
	if state == SLEEP:
		show_anger()

	if multiplayer.is_server():
		act(delta)
		global_position += velocity * delta
		global_position.y = max(global_position.y, get_ground(global_position) + 0.5) # It has no collision, so it could fly through the ground
		send_place()
	else: # The position only comes 20 times a second. In between, it keeps moving with the same speed, and glides towards it
		network_position += velocity * delta
		global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		quaternion = quaternion.slerp(network_rotation, NETWORK_SMOOTHING * delta)

func send_place():
	network_position = global_position
	network_rotation = quaternion

# The fuller the meter is, the more it wakes up. First it opens one eye, then the other, and then it lifts its head
func show_anger():
	MAP_MARKER.text = TEXTS[SLEEP] + " %d%%" % (anger * 100)
	if anger == 0:
		ANIMATION.play("Hang", 0.5)
	else:
		ANIMATION.play("Wake")
		ANIMATION.seek(anger * ANIMATION.current_animation_length, true)

# What it does. Only the host runs this
func act(delta : float):
	for car in _crashes:
		_crashes[car] -= delta
	if state in [HUNT, SWOOP]:
		if has_lost_victim(delta):
			change_state.rpc(RETURN)
			return
		if find_vehicle(_victim.global_position, steal_distance) != null:
			change_state.rpc(STEAL)

	match state:
		SLEEP:
			velocity = Vector3.ZERO
			global_transform = HANG_SPOT.global_transform
			if _time < rest_time:
				return
			var player = find_noisy_player()
			if player == null:
				anger = max(anger - delta / calm_time, 0.0)
				return
			anger = min(anger + hear(player) / full_meter * delta, 1.0)
			if anger == 1:
				_victim = player
				_quiet_time = 0.0
				change_state.rpc(SCREAM)
		SCREAM:
			if _time > SCREAM_TIME:
				change_state.rpc(TAKE_OFF)
		TAKE_OFF: # First it falls, and then it flies forward
			anger = 0.0
			if _time > TAKE_OFF_TIME:
				change_state.rpc(HUNT)
			elif _time > 1.0:
				speed_up(-global_basis.z * fly_speed, ACCELERATION, delta)
			elif _time > 0.3:
				speed_up(Vector3.DOWN * 8, ACCELERATION, delta)
		HUNT:
			_circle += fly_speed / circle_size * delta
			var side = Vector3(sin(_circle), 0, cos(_circle)) * circle_size
			fly_to(get_sky(_victim.global_position + side), fly_speed, ACCELERATION, delta)
			if _time > swoop_wait and can_hit(_victim):
				change_state.rpc(SWOOP)
		SWOOP:
			_goal = get_chest(_victim)
			fly_to(_goal, swoop_speed, DIVE_ACCELERATION, delta)
			if not can_hit(_victim):
				change_state.rpc(HUNT)
			elif global_position.distance_to(_goal) < swoop_speed * CLAW_HIT_TIME:
				change_state.rpc(HUNT if is_blocked(_goal) else CLAW)
		CLAW:
			fly_to(_goal, swoop_speed, DIVE_ACCELERATION, delta)
			if _time > CLAW_HIT_TIME and not _has_hit:
				_has_hit = true
				_goal = global_position + Vector3(velocity.x, 6, velocity.z) # Up again, the same way
				if _victim != null and can_hit(_victim) and global_position.distance_to(get_chest(_victim)) < reach:
					hit_player.rpc(_victim.get_path())
					clawed.emit(_victim)
			if _time > CLAW_TIME:
				change_state.rpc(HUNT)
		STEAL:
			_car = find_vehicle(global_position, lose_distance) # It looks again all the time, so it can change its mind
			if _car == null:
				change_state.rpc(RETURN)
				return
			var grip = _car.BAT_GRIP.global_position
			var distance = global_position.distance_to(grip)
			if distance < 1.0:
				_car_spot = get_car_spot()
				take_car.rpc(_car.get_path())
				stole.emit(_car)
			else: # It slows down before it lands on the roof
				var new_velocity = _car.linear_velocity + global_position.direction_to(grip) * min(3 + distance * 2, swoop_speed)
				speed_up(new_velocity.limit_length(steal_speed), DIVE_ACCELERATION, delta)
				turn_to(-_car.global_basis.z if distance < 8 else velocity, CARRY_TILT, delta)
		CARRY:
			var way = get_sky(global_position) - global_position
			var to_pile = (_car_spot.global_position - global_position) * Vector3(1, 0, 1)
			way += to_pile.limit_length(max(10 - way.y, 2)) # Mostly up at first, so it doesn't drag the car through the trees
			speed_up(way.normalized() * carry_speed, ACCELERATION, delta)
			turn_to(to_pile, CARRY_TILT, delta)
			if to_pile.length() < 1.5:
				change_state.rpc(DROP)
		DROP:
			var place = _car_spot.global_position + Vector3.UP * (_car.BAT_GRIP.position.y + 1)
			speed_up((place - global_position).limit_length(carry_speed), ACCELERATION, delta)
			turn_to(-_car_spot.global_basis.z, 0, delta)
			var is_turned = global_basis.z.dot(_car_spot.global_basis.z) > 0.98 # So the car can drive straight away from the pile
			if global_position.distance_to(place) < 0.1 and is_turned:
				drop_car.rpc()
				change_state.rpc(RETURN)
		RETURN:
			var place = HANG_SPOT.to_global(LANDING)
			var distance = global_position.distance_to(place)
			if distance < 1.0:
				change_state.rpc(LAND)
			else:
				var is_far = distance > flight_height * 1.5
				fly_to(get_sky(place) if is_far else place, min(3 + distance, fly_speed), ACCELERATION, delta)
		LAND:
			velocity = Vector3.ZERO
			global_transform = _start.interpolate_with(HANG_SPOT.global_transform, smoothstep(0, TAKE_OFF_TIME, _time))
			if _time > TAKE_OFF_TIME:
				_victim = null
				change_state.rpc(SLEEP)

# ---- Ears ----

# The player who makes the loudest noise it can hear. It is null if it is quiet
func find_noisy_player() -> CharacterBody3D:
	var loudest = null
	var most_noise = 0.0
	for player in PLAYERS.get_children():
		if player is CharacterBody3D and is_free(player) and hear(player) > most_noise: # The waiting screen is also in there
			loudest = player
			most_noise = hear(player)
	return loudest

func can_hear(player : CharacterBody3D) -> bool:
	return is_free(player) and hear(player) > 0

# How loud the player is from where the bat is. The further away, the lower. Its height doesn't count
func hear(player : CharacterBody3D) -> float:
	var distance = ((player.global_position - global_position) * Vector3(1, 0, 1)).length()
	if not player.driving:
		var speed = player.velocity.length()
		if player.is_down or player._is_crouching or speed < 0.5: # Standing still
			return 0.0
		return (sprint_noise if speed > sprint_speed else walk_noise) - distance
	var car = player.car
	var noise = 0.0
	if car.is_on("Engine"):
		noise = (lerp(idle_noise, engine_noise, car.throttle) - distance) * lerp(idle_fill, engine_fill, car.throttle)
	if _crashes.get(car, 0.0) > 0:
		noise = max(noise, crash_noise - distance)
	if car.is_on("Horn") or ("Siren sound" in car.switches and car.is_on("Siren sound")):
		noise = max(noise, horn_noise - distance)
	return noise

# The Damage node in each vehicle calls this every time it crashes
func hear_crash(_crash_speed : float, car : RigidBody3D):
	_crashes[car] = crash_echo

# ---- The player ----

# Don protects everyone at his place
func is_free(player : CharacterBody3D) -> bool:
	return not player.is_dead and not MAP.is_at_garage(player.global_position)

func has_lost_victim(delta : float) -> bool:
	if _victim == null or not is_free(_victim):
		return true
	if _victim.driving and _victim.car.carried_by != null: # Another bat was faster
		return true
	_quiet_time = 0.0 if can_hear(_victim) else _quiet_time + delta
	return _quiet_time > lose_time or global_position.distance_to(_victim.global_position) > lose_distance

# It waits until you stand up again, and while another monster has you
func can_hit(player : CharacterBody3D) -> bool:
	return is_free(player) and not player.driving and not player.is_down and player.caught_by == null

func get_chest(player : CharacterBody3D) -> Vector3:
	return player.global_position + Vector3.UP * 1.2

# If there is a tree or something else between its claws and the point
func is_blocked(point : Vector3) -> bool:
	var ray = PhysicsRayQueryParameters3D.create(global_position, point, 1)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Like when a car hits you, only your own computer knocks you over
@rpc("call_local")
func hit_player(player_path : NodePath):
	SOUNDS.CLAW_HIT.play()
	var player = get_node(player_path)
	if player.is_multiplayer_authority():
		player.take_damage(damage)
		player.get_knocked_over(velocity.normalized() * 5, 0.0)

# ---- The vehicles ----

# The closest one to this place. It is null if there is none within the distance
func find_vehicle(place : Vector3, distance : float) -> RigidBody3D:
	var closest = null
	for car in get_tree().get_nodes_in_group("Car"):
		var car_distance = place.distance_to(car.global_position)
		var is_on_pile = car.driver <= 0 and NEST.global_position.distance_to(car.global_position) < pile_size # Players have an id above 0
		if car_distance < distance and car.carried_by == null and not is_on_pile and not MAP.is_at_garage(car.global_position):
			closest = car
			distance = car_distance
	return closest

# The first place on the pile without a vehicle. If it is full, it just drops it on top of another one
func get_car_spot() -> Marker3D:
	for spot in CAR_SPOTS.get_children():
		var is_empty = func(car): return car == _car or car.global_position.distance_to(spot.global_position) > 3.0
		if get_tree().get_nodes_in_group("Car").all(is_empty):
			return spot
	return CAR_SPOTS.get_children().pick_random()

@rpc("call_local")
func take_car(car_path : NodePath):
	_car = get_node(car_path)
	_car.get_carried(self)
	change_state(CARRY)

@rpc("call_local")
func drop_car():
	_car.get_dumped()
	_car = null

# ---- Flying ----

func speed_up(new_velocity : Vector3, acceleration : float, delta : float):
	velocity = velocity.move_toward(new_velocity, acceleration * delta)

func fly_to(goal : Vector3, speed : float, acceleration : float, delta : float):
	speed_up(global_position.direction_to(goal) * speed, acceleration, delta)
	turn_to(velocity, MAX_TILT, delta)

# The point high above the ground at this place
func get_sky(place : Vector3) -> Vector3:
	return Vector3(place.x, get_ground(place) + flight_height, place.z)

# The height of the ground at this place. It can also fly a bit outside the map
func get_ground(place : Vector3) -> float:
	var edge = Vector2(MAP.map_width, MAP.map_length) / 2 - Vector2.ONE * 5
	return MAP.get_ground_point(Vector2(place.x, place.z).clamp(-edge, edge)).y

func turn_to(direction : Vector3, max_tilt : float, delta : float):
	var flat = Vector2(direction.x, direction.z).length()
	if flat < 0.1: # Straight up or down, so it keeps looking the same way
		return
	var tilt = clamp(atan2(direction.y, flat), -deg_to_rad(max_tilt), deg_to_rad(max_tilt))
	var goal = Quaternion.from_euler(Vector3(tilt, atan2(-direction.x, -direction.z), 0))
	quaternion = quaternion.slerp(goal, TURN_SPEED * delta)
