extends RayCast3D

# Moves the player when they have rollerblades on their feet. The raycast sees which ground they are on, and how steep it is.
# You push with W, and keep rolling when you let go. Shift pushes harder, but costs stamina. S brakes, and you turn towards where you look.
# Hills give you speed for free on the way down, and cost stamina on the way up.
# The rollerblades are a thing like the flashlight (Part.gd), so you can also hang them on your belt or drop them

const PUSH_SPEED = 9.0 # The fastest you can get on a flat road. You sprint 6.5
const UPHILL_SPEED = 5.0
const ROUGH_SPEED = 2.0 # On the forest floor and the dirt
const PUSH = 3.0 # How fast you get up to speed
const SPRINT = 1.4 # All the speeds above get this much higher when you sprint
const TURN = 8.0 # How hard you can turn. The faster you go, the wider you turn

const ROLL_BRAKE = 0.25 # Lower rolls longer
const AIR_BRAKE = 0.0015 # Grows with the speed, so there is a limit to how fast you go downhill
const BRAKE = 6.0 # When you hold S
const ROUGH_BRAKE = 6.0

const UPHILL = 0.3 # Hills that are less steep than this don't cost any stamina. 1 is 1 meter up for each 10 meters
const CLIMB_STAMINA = 0.3 # Stamina each second on a hill of 1. A hill of 2 costs double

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
var is_pushing : bool = false # The Synchronizer node sends it to your friends, so they see the right animation
var stamina_use : float = 0.0 # How much stamina the hill costs each second. Sprinting costs extra (PlayerMovement.gd)
var _take_off_timer : float = 0.0

@onready var PLAYER = get_parent()

# ---- On and off ----

# When you hold them in your hand
func can_put_on() -> bool:
	return rollerblades == null and PLAYER.can_use_hands() and PLAYER.carried != null and PLAYER.carried.type == "Rollerblades"

# When you look down at them, and there is nothing else to use there
func can_take_off() -> bool:
	if rollerblades == null or PLAYER._relative_pitch > deg_to_rad(LOOK_DOWN) or PLAYER.caught_by != null or not PLAYER.can_use_hands():
		return false
	if PLAYER.has_big_part() or PLAYER._place != null or PLAYER.get_storage() != null or PLAYER.get_battery_car() != null:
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
	if PLAYER.is_on_floor():
		roll(delta)

	var old_velocity = Vector3(PLAYER.velocity.x, 0, PLAYER.velocity.z)
	PLAYER.move_and_slide()
	if PLAYER.is_on_wall():
		var lost_speed = (old_velocity - PLAYER.velocity.slide(Vector3.UP)).length()
		if lost_speed > PLAYER.SAFE_EXIT_SPEED:
			PLAYER.get_knocked_over(old_velocity, lost_speed)

func roll(delta : float):
	force_raycast_update()
	var ground = get_collider()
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
	elif is_rough and (not direction or velocity.length() > top_speed):
		brake = ROUGH_BRAKE
	velocity = velocity.move_toward(Vector3.ZERO, brake * delta)
	PLAYER.velocity.x = velocity.x
	PLAYER.velocity.z = velocity.z

# Where you want to go, seen from where you look. S is not here, because it only brakes
func get_direction() -> Vector3:
	var direction = Vector3(Input.get_axis("left", "right"), 0, -Input.get_action_strength("forward"))
	return direction.rotated(Vector3.UP, PLAYER._relative_yaw).normalized()
