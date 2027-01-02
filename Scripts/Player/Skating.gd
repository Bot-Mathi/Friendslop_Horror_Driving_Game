extends RayCast3D

# Moves the player when they have rollerblades on their feet. The raycast sees which ground they are on, and how steep it is.
# You push with W, and keep rolling when you let go. Shift pushes harder, but costs stamina. S brakes, and you turn towards where you look.
# Hills give you speed for free on the way down, and cost stamina on the way up.
# Click on a vehicle and keep holding the button, and it pulls you along. You let go with the same speed as the vehicle.
# The rollerblades are a thing like the flashlight (Part.gd), so you can also hang them on your belt or drop them

const PUSH_SPEED = 10.5 # The fastest you can get on a flat road. You sprint 6.5
const UPHILL_SPEED = 6.0
const ROUGH_SPEED = 2.0 # On the forest floor and the dirt
const PUSH = 3.5 # How fast you get up to speed
const SPRINT = 1.4 # All the speeds above get this much higher when you sprint
const TURN = 8.0 # How hard you can turn. The faster you go, the wider you turn

const ROLL_BRAKE = 0.25 # Lower rolls longer
const AIR_BRAKE = 0.0015 # Grows with the speed, so there is a limit to how fast you go downhill
const BRAKE = 6.0 # When you hold S
const ROUGH_BRAKE = 6.0

const UPHILL = 0.3 # Hills that are less steep than this don't cost any stamina. 1 is 1 meter up for each 10 meters
const CLIMB_STAMINA = 0.3 # Stamina each second on a hill of 1. A hill of 2 costs double

const ARM_LENGTH = 0.8 # How far you are from the place you hold on to
const REACH = 1.2 # How much further away than that you can grab it from
const PULL = 20.0 # How hard your arm can pull you. Higher means you can grab faster vehicles
const MAX_GAP = 1.5 # When the vehicle is this many meters ahead of your arm, you lose your grip

const HEIGHT = 0.1 # How much taller they make you
const LOOK_DOWN = -55.0 # How many degrees you have to look down to take them off
const TAKE_OFF_TIME = 1.0 # Seconds you hold E

var rollerblades : RigidBody3D: # The ones on your feet. It is null if you don't wear any
	set(new_rollerblades):
		if rollerblades != null:
			rollerblades.get_node("Rollerblades_Model").show()
		rollerblades = new_rollerblades
		if rollerblades != null: # You see them on your feet instead of in your hand
			rollerblades.get_node("Rollerblades_Model").hide()
			PLAYER.BODY.show_rollerblades(true, rollerblades.get_node("Rollerblades_Model").color)
		else:
			PLAYER.BODY.show_rollerblades(false)
var pairs : int = 0 # How many pairs you got from the game. Each pair needs its own name (Players.gd)
var is_pushing : bool = false # The Synchronizer node sends it to your friends, so they see the right animation
var is_braking : bool = false # It is also sent to them, so they can hear it
var stamina_use : float = 0.0 # How much stamina the hill costs each second. Sprinting costs extra (PlayerMovement.gd)
var _take_off_timer : float = 0.0
var _climb_speed : float = 0.0 # How fast the hill moves you up. Less than 0 is down

var vehicle : RigidBody3D # The one you hold on to. It is null if you don't hold on to any
var hand_place : Vector3 # Where your hand is on the vehicle
var spot : Vector3 # Where you roll, seen from the vehicle. The Synchronizer node sends it to your friends

@onready var PLAYER = get_parent()

# ---- On and off ----

# When you hold them in your hand
func can_put_on() -> bool:
	return rollerblades == null and PLAYER.can_use_hands() and PLAYER.carried != null and PLAYER.carried.type == "Rollerblades"

# When you look down at them, and there is nothing else to use there
func can_take_off() -> bool:
	if rollerblades == null or PLAYER._relative_pitch > deg_to_rad(LOOK_DOWN) or PLAYER.caught_by != null or not PLAYER.can_use_hands():
		return false
	if PLAYER.has_big_part() or PLAYER._place != null or PLAYER.get_storage() != null or PLAYER.get_hood_car() != null or PLAYER.get_battery_car() != null:
		return false
	return not PLAYER.can_interact()

# It starts over if you let go of E or look away
func hold_take_off(delta : float):
	if not can_take_off() or not Input.is_action_pressed("interact"):
		if _take_off_timer > 0:
			PLAYER.RETICAL.fill = 0
		_take_off_timer = 0.0
		return
	if _take_off_timer < TAKE_OFF_TIME:
		_take_off_timer = min(_take_off_timer + delta, TAKE_OFF_TIME)
		PLAYER.RETICAL.fill = _take_off_timer / TAKE_OFF_TIME
		if _take_off_timer == TAKE_OFF_TIME:
			ask_to_take_off.rpc_id(1)

# The host answers these, so everyone does it in the same order if you also pick something up
@rpc("any_peer", "call_local")
func ask_to_put_on():
	if can_put_on():
		put_on.rpc()

@rpc("any_peer", "call_local")
func put_on():
	rollerblades = PLAYER.carried
	PLAYER.lose_carried()

@rpc("any_peer", "call_local")
func ask_to_take_off():
	if rollerblades != null:
		take_off.rpc()

# Then you have them in your hand, just like when you pick something up
@rpc("any_peer", "call_local")
func take_off():
	var old_rollerblades = rollerblades
	rollerblades = null
	PLAYER.take_part(old_rollerblades.get_path())

func drop():
	if rollerblades != null:
		rollerblades.drop()
		rollerblades = null

# ---- Skating ----

# The player calls this instead of walk
func skate(delta : float):
	PLAYER.fall(delta)
	PLAYER.jump(delta)
	is_pushing = false
	is_braking = false
	if vehicle != null:
		get_pulled(delta)
	elif PLAYER.is_on_floor():
		roll(delta)

	var old_velocity = Vector3(PLAYER.velocity.x, 0, PLAYER.velocity.z)
	PLAYER.move_and_slide()
	if PLAYER.is_on_wall():
		hit_wall(old_velocity)

# A vehicle is also a wall, but if you both go the same way, it is only a small bump
func hit_wall(old_velocity : Vector3):
	var lost_speed = (old_velocity - PLAYER.velocity.slide(Vector3.UP)).length()
	var hit_vehicle = get_hit_vehicle()
	if hit_vehicle != null:
		var wall = PLAYER.get_wall_normal()
		lost_speed = max((hit_vehicle.linear_velocity - old_velocity).dot(wall), 0.0)
		PLAYER.velocity.x = old_velocity.x + wall.x * lost_speed
		PLAYER.velocity.z = old_velocity.z + wall.z * lost_speed
	if lost_speed > PLAYER.SAFE_EXIT_SPEED:
		PLAYER.get_knocked_over(old_velocity, lost_speed)

func get_hit_vehicle() -> RigidBody3D:
	for i in PLAYER.get_slide_collision_count():
		var body = PLAYER.get_slide_collision(i).get_collider()
		if body != null and body.is_in_group("Car"):
			return body
	return null

func roll(delta : float):
	force_raycast_update()
	var ground = get_collider()
	if ground != null:
		_climb_speed = PLAYER.velocity.slide(get_collision_normal()).y
	else: # You rolled over the end of a ramp, so you fly on in the same direction
		PLAYER.velocity.y = max(PLAYER.velocity.y, _climb_speed)
	var is_rough = ground != null and (ground.is_in_group("Grass") or ground.is_in_group("Dirt"))
	var hill = get_collision_normal().slide(Vector3.UP) * 9.8 # Points downhill. Longer is steeper
	var velocity = Vector3(PLAYER.velocity.x, 0, PLAYER.velocity.z)
	var direction = get_direction()
	if is_rough: # You just walk slowly on the wheels, so the hills don't matter
		hill = Vector3.ZERO

	var uphill = -hill.dot(direction)
	if uphill > UPHILL and PLAYER._is_breathless: # Too tired, so you roll back down
		direction = Vector3.ZERO

	var top_speed = PUSH_SPEED
	if is_rough:
		top_speed = ROUGH_SPEED
	elif uphill > UPHILL:
		top_speed = UPHILL_SPEED
	var push = PUSH
	if PLAYER._is_sprinting:
		top_speed *= SPRINT
		push *= SPRINT

	if direction:
		velocity = velocity.move_toward(direction * velocity.length(), TURN * delta)
		if velocity.length() < top_speed:
			velocity += direction * push * delta
		is_pushing = velocity.length() < top_speed + 0.5 # Faster than that, you just roll
		if is_pushing and uphill > UPHILL:
			stamina_use = uphill * CLIMB_STAMINA

	# The wheels only roll forwards, so a hill can't push you sideways
	if velocity.length() > 0.5:
		hill = hill.project(velocity.normalized())
	velocity += hill * delta

	var brake = ROLL_BRAKE + AIR_BRAKE * velocity.length_squared()
	if Input.is_action_pressed("back"):
		brake = BRAKE
		is_braking = true
	elif is_rough and (not direction or velocity.length() > top_speed):
		brake = ROUGH_BRAKE
	velocity = velocity.move_toward(Vector3.ZERO, brake * delta)
	PLAYER.velocity.x = velocity.x
	PLAYER.velocity.z = velocity.z

# Where you want to go, seen from where you look. S is not here, because it only brakes
func get_direction() -> Vector3:
	var direction = Vector3(Input.get_axis("left", "right"), 0, -Input.get_action_strength("forward"))
	return direction.rotated(Vector3.UP, PLAYER._relative_yaw).normalized()

# ---- Holding on to a vehicle ----

# You use your left hand, so you can still have something small in the right one
func can_hold_on() -> bool:
	if rollerblades == null or vehicle != null or not has_free_hand() or PLAYER.get_vehicle() == null:
		return false
	var distance = PLAYER.RAYCAST_VISION.get_collision_point() - PLAYER.global_position
	return distance.slide(Vector3.UP).length() < ARM_LENGTH + REACH

func has_free_hand() -> bool:
	return PLAYER.can_use_hands() and not PLAYER.has_big_part() and PLAYER.cables == null

func grab_vehicle():
	hold_on.rpc(PLAYER.get_vehicle().get_path(), PLAYER.RAYCAST_VISION.get_collision_point())

@rpc("call_local")
func hold_on(vehicle_path : NodePath, hand : Vector3):
	vehicle = get_node(vehicle_path)
	hand_place = vehicle.to_local(hand)
	var away = (PLAYER.global_position - hand).slide(Vector3.UP).normalized()
	spot = vehicle.to_local(hand + away * ARM_LENGTH)

@rpc("call_local")
func let_go():
	vehicle = null

# You let go when you release the button, fall over, get in a car or take the rollerblades off
func check_grip():
	if vehicle == null:
		return
	if rollerblades == null or vehicle.carried_by != null or not has_free_hand() or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		let_go.rpc()

# Your arm pulls you towards the spot. If it can't keep up with the vehicle, you lose your grip
func get_pulled(delta : float):
	var gap = (vehicle.to_global(spot) - PLAYER.global_position).slide(Vector3.UP)
	if gap.length() > MAX_GAP:
		let_go.rpc()
		return
	var velocity = Vector3(PLAYER.velocity.x, 0, PLAYER.velocity.z)
	velocity = velocity.move_toward(get_spot_velocity() + gap * 5, PULL * delta)
	PLAYER.velocity.x = velocity.x
	PLAYER.velocity.z = velocity.z
	spot.y = vehicle.to_local(PLAYER.global_position).y # The ground decides the height

# When the vehicle turns, the spot swings around it
func get_spot_velocity() -> Vector3:
	var arm = vehicle.global_basis * spot
	return (vehicle.linear_velocity + vehicle.angular_velocity.cross(arm)).slide(Vector3.UP)

# Your friends place you next to the vehicle they see. Otherwise you would be a bit behind it, because of the internet
func follow_vehicle(delta : float):
	PLAYER.global_position += get_spot_velocity() * delta
	PLAYER.global_position = PLAYER.global_position.lerp(vehicle.to_global(spot), PLAYER.NETWORK_SMOOTHING * delta)

# The way from you to your hand
func get_hand_yaw() -> float:
	var direction = vehicle.to_global(hand_place) - PLAYER.global_position
	return atan2(-direction.x, -direction.z)
