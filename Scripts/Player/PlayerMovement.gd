extends CharacterBody3D

const SPEED_DEFAULT = 3.5
const SPEED_SPRINT = 6.5
const SPEED_CROUCH = 1.8
const SPEED_BREATHLESS = 1.2
const ACCELERATION = 20.0 # How fast you start and stop. Lower feels heavier
const AIR_ACCELERATION = 5.0 # Low, so you can't turn around in the middle of a jump

const MAX_STAMINA = 6.0 # Seconds you can sprint
const STAMINA_REGAIN = 0.75 # Stamina you get back each second
const JUMP_STAMINA = 0.8 # Each jump costs this much

const JUMP_VELOCITY = 5.2
const JUMP_GRAVITY = 1.5 # Gravity on the way up
const FALL_GRAVITY = 2.2 # Higher than on the way up, so you don't float
const JUMP_HELP_TIME = 0.12 # You can press jump this many seconds too early or too late

const FOV_DEFAULT = 75.0
const FOV_SPRINT = 83.0
const BOB_SIZE = 0.015 # How much the head moves when you walk. It grows with the speed
const BOB_PER_METER = 3.0 # Higher means shorter steps

const CROUCH_ANIMATION_SPEED = 3.0
const BOUNCE_SPEED = 0.8 # How much speed you keep each time you hit a tree
const MAX_JUMP_OUT_SPEED = 15.0 # So you don't slide too far away when you jump out of a moving car
const SLIDE_BRAKE = 12.0 # How fast you stop sliding on the ground
const LONG_FALL = 30.0 # When you are this many meters away from where you fell out, you stop much faster
const LIE_TIME = 1.5 # Seconds you lie still before you start to stand up
const STAND_UP_TIME = 2.6 # How long the "StandUp" animation is

const MAX_LOOK_BACK = 130.0 # How many degrees you can look to each side in a vehicle

const DOOR_TIME = 1.0 # Seconds you hold E to get in or out of the car
const DOOR_OPENS = 0.3 # How much of that time goes by before the door opens
const MAX_DOOR_DISTANCE = 5.0
const SAFE_EXIT_SPEED = 6.9 # Get out faster than this (25 km/h), and you fall

const MAX_HEALTH = 100.0
const CRASH_DAMAGE = 0.5 # HP you lose for each km/h when the car crashes
const JUMP_OUT_DAMAGE = 0.33 # The same, but when you jump out of a moving car
const FALL_DAMAGE = 2.5 # HP you lose for each meter you fall when you jump out while the bat carries the car
const HIT_UP_SPEED = 5.0 # How fast you fly up when a car drives into you

const TAZED_TIME = 8.0 # Seconds you are paralyzed. It is also how long the "Tazed" animation is
const KNEEL_DEPTH = 0.4 # How far down your head goes when you fall to your knees

const CABLES = preload("res://Scenes/Car/Cables.tscn")
const BATTERY_REACH = 0.3 # How many meters from the battery you can look, and still use the cables

const PULL_TIME = 5.0 # Seconds you hold E to pull the doll off a car
const FACE_PULL_TIME = 2.0 # The same for a friend's face

const NETWORK_SMOOTHING = 15.0 # How fast your friends glide to their new position. Lower is smoother, but more behind


var health : float = MAX_HEALTH
var is_dead : bool: # You lie on the ground until you press respawn
	get: return health == 0
var _stamina : float = MAX_STAMINA
var _is_sprinting : bool = false
var _is_breathless : bool = false # You ran out of stamina, and have to catch your breath
var _floor_timer : float = 0.0 # Above 0 if you just stood on the floor
var _jump_timer : float = 0.0 # Above 0 if you just pressed jump
var _walk_distance : float = 0.0
var _land_dip : float = 0.0 # How far down the head goes when you land

var _is_crouching : bool = false
var _holding_crouch : bool = false

var _relative_pitch: float
var _relative_yaw : float
@export var seat : Marker3D
var car : RigidBody3D # The car the player is sitting in
var door : StaticBody3D # The door the player got in through
var is_driver : bool: # The passenger on the Vespa can become the driver, so always ask the car
	get: return car != null and car.driver == get_multiplayer_authority()
var _held_door : StaticBody3D # The door you are holding E on
var _door_timer : float = 0.0 # Seconds you have held E

var is_reading : bool = false # Holding the book with all the parts and switches (Book.gd)

var carried : RigidBody3D # The car part or the tool in your hands
var belt = [null, null, null] # The small things you have. The one in your hand keeps its place, so you can put it back
var _place : Node3D # The empty place on the car you look at, where the part fits
var _place_timer : float = 0.0 # Seconds you have held E to put the part on
var _is_putting_on : bool = false # Your friends also get this, so they can hear you work

var cables : Node3D # The cables in your hands, from the battery in a car (Cables.gd)

var is_down : bool = false # Fell out of the car, and not standing yet
var _lying : float = 0.0 # 1 is flat on the stomach, 0 is standing
var _lie_timer : float = 0.0
var _fly_yaw : float = 0.0 # The way the body points while you are down
var _fall_start : Vector3 # Where you fell out of the car
var _has_landed : bool = false # You hit the ground after you fell out
var _hit_by : RigidBody3D # The car that knocked you over, or that you jumped out of in the air. It goes through you while you are down

var _tazed_timer : float = 0.0 # Seconds left until you can move again
var _kneel_depth : float = 0.0 # How far down your head is right now
var is_tazed : bool:
	get: return _tazed_timer > 0
var caught_by : CharacterBody3D # The policeman or the Thin One who holds you
var is_dragged : bool: # Through the forest. Only light saves you, so you can still use your flashlight
	get: return caught_by != null and caught_by.is_in_group("ThinOne")

var doll : RigidBody3D # The doll on your face (Doll.gd)
var _pull_timer : float = 0.0 # Seconds you have pulled in a doll. Your friends also get this, so they can hear it

var network_position : Vector3 # Where this player is on their own computer. The Synchronizer node sends it to everyone

@export var sensitivity : float = 0.005
@export var driving : bool = false

@onready var CAMERA_POSITION := $Neck
@onready var CAMERA := $Neck/Camera3D
@onready var ANIMATION_PLAYER = $AnimationPlayer
@onready var PLAYER_ANIMATION = $PlayerAnimation
@onready var PLAYER_SOUNDS = $PlayerSounds
@onready var HAND_SOUNDS = $HandSounds
@onready var BODY = $Body
@onready var SKATING = $Skating # The rollerblades
@onready var CROUCH_SHAPECAST = $ShapeCast3D
@onready var RAYCAST_VISION = $Neck/Camera3D/RayCast3D
@onready var PART_RAY = $Neck/Camera3D/PartRay # Only sees the loose parts, also when they lie under a vehicle
@onready var STORAGE_RAY = $Neck/Camera3D/StorageRay # Only sees the trunks, and the things in them
@onready var RETICAL = $UserInterface/CenterContainer
@onready var INTERACT_TEXT = $UserInterface/InteractText
@onready var HANDBRAKE_TEXT = $UserInterface/HandbrakeText
@onready var BOOK = $Book
@onready var INVENTORY_BAR = $UserInterface/InventoryBar
@onready var STUN_BLUR = $UserInterface/StunBlur
@onready var STAMINA_METER = $UserInterface/StaminaMeter
@onready var HEALTH_TEXT = $UserInterface/HealthText
@onready var DEATH_SCREEN = $UserInterface/DeathScreen
@onready var ESCAPE_MENU = $UserInterface/EscapeMenu
@onready var MAP = $"../../Map"
@onready var START_PLACE = global_transform # You respawn here

func _ready():
	network_position = global_position
	if is_multiplayer_authority(): # This is your own player
		CAMERA.make_current()
	else: # This is one of your friends. They move their player on their own computer
		set_process_input(false)
		set_process_unhandled_input(false)
		$UserInterface.hide()

func _process(delta: float) -> void:
	_tazed_timer = max(_tazed_timer - delta, 0.0)
	if is_down: # A car hit you
		_tazed_timer = 0.0

	if is_multiplayer_authority():
		network_position = global_position
		is_reading = driving and not is_tazed and _held_door == null and Input.is_action_pressed("crouch") # Ctrl

	if _held_door != null and _door_timer > DOOR_TIME * DOOR_OPENS:
		var open_doors = _held_door.owner.open_doors
		if not _held_door.get_parent() in open_doors:
			open_doors.append(_held_door.get_parent())

# The position only comes 20 times a second. In between, your friends keep moving with the same speed,
# and glide towards the position. Otherwise it looks choppy
func follow_network(delta : float):
	if driving:
		sit_in_car()
	elif is_dragged:
		be_dragged(delta)
	elif caught_by != null:
		hang(delta)
	else:
		if SKATING.vehicle != null:
			SKATING.follow_vehicle(delta)
		else:
			network_position += velocity * delta
			global_position = global_position.lerp(network_position, NETWORK_SMOOTHING * delta)
		lean_body() # Also when they stand, so they never get stuck lying down after they respawn
		CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0) # The doll on their face follows it

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		open_or_close_menu()

	# First, so you can also take your flashlight and turn it on while the Thin One drags you
	for slot in belt.size():
		if event.is_action_pressed("slot_" + str(slot + 1)):
			INVENTORY_BAR.pop_up()
			if can_use_hands():
				ask_to_use_slot.rpc_id(1, slot)
	if event.is_action_pressed("flashlight") and has_flashlight() and can_use_hands():
		turn_flashlight.rpc(not carried.is_on)

	if caught_by != null or is_tazed:
		return

	if not driving and not is_down:
		# Crouch Logic
		if event.is_action_pressed("crouch"): # Hold to Crouch
			_holding_crouch = true
			if _is_crouching == false:
				crouching(true)
		if event.is_action_released("crouch") and _is_crouching: # Release to uncrouch
			_holding_crouch = false
			if CROUCH_SHAPECAST.is_colliding() == false:
				crouching(false)
			elif CROUCH_SHAPECAST.is_colliding() == true:
				uncrouch_check()
			
	if event.is_action_pressed("drop") and carried != null:
		drop_part.rpc()

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and SKATING.can_hold_on() and not ESCAPE_MENU.visible:
		SKATING.grab_vehicle()

	if event.is_action_pressed("interact") and _place == null: # Otherwise you are putting a part on
		if get_battery_car() != null:
			ask_to_use_cables.rpc_id(1, get_battery_car().get_path())
		elif can_interact():
			var body = get_body()
			print_debug(body)
			if body.is_in_group("Part"):
				ask_to_take_part.rpc_id(1, body.get_path())
			elif body.is_in_group("Handbrake"):
				car.lock_handbrake.rpc(not car.handbrake_locked)
			else:
				var seat_body = door if driving else body.owner.get_free_seat(body)
				grab_door.rpc(seat_body.get_path())
				if _is_crouching:
					crouching(false)
		elif get_gate() != null:
			ask_to_unlock.rpc_id(1, get_gate().get_path())
		elif get_sell_place() != null:
			get_sell_place().ask_to_sell.rpc_id(1)
		elif get_storage() != null:
			use_storage()
		elif get_hood_car() != null:
			var hood_car = get_hood_car()
			hood_car.turn_switch.rpc("Open hood", not hood_car.switches["Open hood"])
		elif SKATING.can_put_on():
			SKATING.ask_to_put_on.rpc_id(1)

func open_or_close_menu():
	if ESCAPE_MENU.visible:
		ESCAPE_MENU.hide()
		if not DEATH_SCREEN.visible: # You need the mouse there
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		ESCAPE_MENU.open()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

# Getting in and out takes a second. It stops if you let go of E, or if the car drives away from you
func hold_door(delta : float):
	if _held_door == null:
		return

	var outside = _held_door.get_parent().get_node("out_of_car_pos").global_position
	if not Input.is_action_pressed("interact") or is_down or global_position.distance_to(outside) > MAX_DOOR_DISTANCE:
		let_go_of_door.rpc()
		return

	if _door_timer == DOOR_TIME: # Already asked. The host answers in a moment
		return
	_door_timer = min(_door_timer + delta, DOOR_TIME)
	RETICAL.fill = _door_timer / DOOR_TIME
	if _door_timer == DOOR_TIME:
		if driving:
			get_out_of_car.rpc()
		else:
			ask_to_get_in.rpc_id(1, _held_door.get_path())

# The functions with @rpc run on everyone's computer, so your friends see you do the same thing
@rpc("call_local")
func grab_door(door_path : NodePath):
	_held_door = get_node(door_path)

@rpc("call_local")
func let_go_of_door():
	if _held_door == null:
		return
	_held_door.owner.open_doors.erase(_held_door.get_parent())
	_held_door = null
	_door_timer = 0
	RETICAL.fill = 0

# Walks up to the door, and looks at the seat
func walk_to_door(delta : float):
	var outside = _held_door.get_parent().get_node("out_of_car_pos").global_position
	velocity = Vector3.ZERO
	global_position = global_position.move_toward(outside, SPEED_SPRINT * delta)

	var look_at = _held_door.get_parent().get_node("seat_pos").global_position + Vector3.UP * 0.95
	var direction = CAMERA.global_position.direction_to(look_at)
	_relative_yaw = lerp_angle(_relative_yaw, atan2(-direction.x, -direction.z), 12 * delta)
	_relative_pitch = lerp_angle(_relative_pitch, asin(direction.y), 12 * delta)
	CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0)

# How far the head has moved through the door. The hands and the body are animated to fit this
func get_climb_offset() -> Vector3:
	var inside = _held_door.get_parent().get_node("seat_pos")
	var outside = _held_door.get_parent().get_node("out_of_car_pos")

	var offset = (inside.global_position - outside.global_position) * 0.55
	offset -= inside.global_basis.z * 0.25 # A bit forward, in front of the seat's back
	if driving: # Lean straight out to the side
		var side = sign(inside.to_local(outside.global_position).x) # -1 is left, 1 is right
		offset = inside.global_basis.x * side * 0.6
	offset += Vector3.DOWN * 0.15 # Mind your head
	return CAMERA_POSITION.global_basis.inverse() * offset * _door_timer / DOOR_TIME

# Only the host answers this, so two people can't take the same seat
@rpc("any_peer", "call_local")
func ask_to_get_in(door_path : NodePath):
	var body = get_node(door_path)
	var free_seat = body.owner.get_free_seat(body)
	if free_seat != null:
		get_in_car.rpc(free_seat.get_path())

@rpc("any_peer", "call_local")
func get_in_car(door_path : NodePath):
	var body = get_node(door_path)
	let_go_of_door()
	put_away() # You need your hands in the car
	CAMERA.position = Vector3.ZERO
	crouching(false)
	ANIMATION_PLAYER.play("RESET")
	seat = body.get_parent().get_node("seat_pos")
	_relative_yaw = 0
	_relative_pitch = deg_to_rad(-10) # Look a bit down, so you see your hands on the wheel
	velocity = Vector3.ZERO
	# global_rotation = seat.global_rotation
	self.set_collision_mask_value(1, false)
	self.set_collision_mask_value(3, true)
	driving = true
	door = body
	car = body.owner
	if body.is_in_group("Driver"):
		car.set_driver(get_multiplayer_authority())
	else:
		car.passenger = get_multiplayer_authority()
	car.get_node("Damage").big_crash.connect(fly_out_of_car)
	car.get_node("Damage").crash.connect(crash)

@rpc("call_local")
func get_out_of_car():
	if not driving: # A crash threw you out at the same moment
		return
	leave_car()
	CAMERA.position = Vector3.ZERO
	seat = door.get_parent().get_node("out_of_car_pos")
	global_position = seat.global_position
	# Reset player rotation to the exit position
	global_rotation = seat.global_rotation
	# Don't let the car's pitch/roll affect walking
	global_rotation.x = 0
	global_rotation.z = 0
	# Reset the camera hierarchy
	CAMERA_POSITION.rotation = Vector3.ZERO
	CAMERA.rotation.x = 0
	# Reset camera look values
	_relative_yaw = global_rotation.y
	_relative_pitch = 0

	# You keep the speed of the car
	velocity = car.linear_velocity
	if velocity.length() > SAFE_EXIT_SPEED or car.carried_by != null:
		if car.carried_by == null: # With the bat, only the fall hurts
			take_damage(velocity.length() * 3.6 * JUMP_OUT_DAMAGE)
		fall_down(velocity.limit_length(MAX_JUMP_OUT_SPEED))
		# The position is at the feet, so move it up and back to get the stomach next to the door
		global_position += Vector3.UP - velocity.normalized()
	if car.carried_by != null: # The bat flies high, so it is a long way down
		var ground = MAP.get_ground_point(Vector2(global_position.x, global_position.z))
		take_damage((global_position.y - ground.y) * FALL_DAMAGE)
		_hit_by = car # So it doesn't push you around in the air
		add_collision_exception_with(_hit_by)
	network_position = global_position

func leave_car():
	let_go_of_door()
	self.set_collision_mask_value(1, true)
	self.set_collision_mask_value(3, false)
	driving = false
	if is_driver:
		car.set_driver(0)
	else:
		car.passenger = 0
	car.get_node("Damage").big_crash.disconnect(fly_out_of_car)
	car.get_node("Damage").crash.disconnect(crash)

# ---- Car parts ----

# Only the host answers this, so two people can't take the same part
@rpc("any_peer", "call_local")
func ask_to_take_part(part_path : NodePath):
	var part = get_node_or_null(part_path)
	if part != null and part.carrier == null and not has_big_part():
		take_part.rpc(part_path)

# Small things get a place on the belt right away. If the belt is full, you only have it in your hand
@rpc("any_peer", "call_local")
func take_part(part_path : NodePath):
	put_away()
	carried = get_node(part_path)
	carried.pick_up(self)
	if carried.is_small and null in belt:
		belt[belt.find(null)] = carried
	INVENTORY_BAR.pop_up()

# Only what is in your hands. Also drops the cables
@rpc("call_local")
func drop_part():
	if carried != null:
		carried.drop()
		lose_carried()
	if cables != null:
		cables.remove()

# The thing in your hands is not yours anymore
func lose_carried():
	if carried in belt:
		belt[belt.find(carried)] = null
	carried = null

# Hold E to put the part you carry on a car. Heavy parts take longer
func put_on_part(delta : float):
	var new_place = get_place()
	if new_place != _place:
		if _place != null:
			_place.owner.PARTS.show_outline(_place, false)
		if new_place != null:
			new_place.owner.PARTS.show_outline(new_place, true)
		_place = new_place
		_place_timer = 0.0
		RETICAL.fill = 0

	_is_putting_on = false
	if _place == null:
		return
	var time = _place.owner.PARTS.PARTS[carried.type].time
	if not Input.is_action_pressed("interact"):
		_place_timer = 0.0
	elif _place_timer < time:
		_is_putting_on = true
		_place_timer = min(_place_timer + delta, time)
		if _place_timer == time:
			ask_to_put_on.rpc_id(1, _place.get_path())
	RETICAL.fill = _place_timer / time

# The place on the car where the part in your hands fits
func get_place() -> Node3D:
	var vehicle = get_vehicle()
	if carried == null or is_down or vehicle == null:
		return null
	return vehicle.PARTS.get_free_place(carried.type, RAYCAST_VISION.get_collision_point())

# The vehicle you look at. It is null if you look at something else
func get_vehicle() -> RigidBody3D:
	if not RAYCAST_VISION.is_colliding():
		return null
	var body = RAYCAST_VISION.get_collider()
	var vehicle = body if body.is_in_group("Car") else body.owner # The seats are also bodies, and the car owns them
	if vehicle == null or not vehicle.is_in_group("Car"):
		return null
	return vehicle

@rpc("any_peer", "call_local")
func ask_to_put_on(place_path : NodePath):
	var place = get_node(place_path)
	if carried != null and place.owner.PARTS.get_free_place(carried.type, place.global_position) == place:
		put_on.rpc(place_path)

@rpc("any_peer", "call_local")
func put_on(place_path : NodePath):
	var place = get_node(place_path)
	place.owner.PARTS.put_on(place, carried)
	carried.queue_free()
	lose_carried()

# ---- The belt ----

func can_use_hands() -> bool:
	return not driving and not is_down and not is_tazed and (caught_by == null or is_dragged) and _held_door == null

# Parts that don't fit on the belt. You need both hands for them
func has_big_part() -> bool:
	return carried != null and not carried.is_small

# The host answers this, so everyone does it in the same order if you also pick something up
@rpc("any_peer", "call_local")
func ask_to_use_slot(slot : int):
	use_slot.rpc(slot)

# Takes the thing from the belt, or puts it back if it already is in your hand
@rpc("any_peer", "call_local")
func use_slot(slot : int):
	var thing = belt[slot]
	if thing == null and not carried in belt: # Don't drop what you carry just because the slot is empty
		return
	var was_in_hand = thing == carried
	put_away()
	if thing != null and not was_in_hand:
		carried = thing
		carried.pick_up(self)

# Frees your hands. What doesn't have a place on the belt falls on the ground
func put_away():
	if cables != null:
		cables.remove()
	if carried == null:
		return
	if carried in belt:
		carried.hang_on_belt(PLAYER_ANIMATION.SLOTS[belt.find(carried)])
		carried = null
	else:
		drop_part()

func has_flashlight() -> bool:
	return carried != null and carried.type == "Flashlight"

@rpc("call_local")
func turn_flashlight(on : bool):
	if has_flashlight():
		carried.is_on = on
		INVENTORY_BAR.pop_up() # So you can see the battery

func drop_everything():
	drop_part()
	SKATING.drop()
	if doll != null: # You are dead or left the game, so she lets go
		doll.fly_off(Vector3.UP * 4)
	for thing in belt:
		if thing != null:
			thing.drop()
	belt.fill(null)

# ---- The trunk, and the crate on the Vespa ----

# The storage you look at. It is null if you can't reach any
func get_storage() -> Node3D:
	if not can_use_hands() or not STORAGE_RAY.is_colliding():
		return null
	var body = STORAGE_RAY.get_collider()
	return body.storage if body.is_in_group("Part") else body.owner.STORAGE

# The seat on the Vespa is right behind the crate, so the closest one counts
func is_storage_closest() -> bool:
	var eyes = CAMERA.global_position
	return get_storage() != null and eyes.distance_to(STORAGE_RAY.get_collision_point()) < eyes.distance_to(RAYCAST_VISION.get_collision_point())

func use_storage():
	var storage = get_storage()
	var body = STORAGE_RAY.get_collider()
	if not storage.is_open:
		storage.CAR.turn_switch.rpc("Open trunk", true)
	elif body.is_in_group("Part") and not has_big_part():
		ask_to_take_part.rpc_id(1, body.get_path())
	elif carried != null and not body.is_in_group("Lid"):
		var point = storage.get_floor_point(carried, storage.to_local(STORAGE_RAY.get_collision_point()))
		ask_to_store.rpc_id(1, storage.get_path(), storage.get_place(carried, point))
	elif storage.lid != null:
		storage.CAR.turn_switch.rpc("Open trunk", false)

# It has the same order as use_storage
func get_storage_text() -> String:
	var storage = get_storage()
	var body = STORAGE_RAY.get_collider()
	if not storage.is_open:
		return "PRESS (E) TO OPEN " + storage.title.to_upper()
	if body.is_in_group("Part") and not has_big_part():
		return "PRESS (E) TO TAKE"
	if carried != null and not body.is_in_group("Lid"):
		return "PRESS (E) TO PUT IN " + storage.title.to_upper() if storage.has_room() else "THE " + storage.title.to_upper() + " IS FULL"
	return "PRESS (E) TO CLOSE " + storage.title.to_upper() if storage.lid != null else ""

@rpc("any_peer", "call_local")
func ask_to_store(storage_path : NodePath, place : Transform3D):
	if carried != null and get_node(storage_path).has_room():
		store.rpc(storage_path, place)

@rpc("any_peer", "call_local")
func store(storage_path : NodePath, place : Transform3D):
	if cables != null:
		cables.remove()
	carried.store(get_node(storage_path), place)
	lose_carried()
	INVENTORY_BAR.pop_up()

# ---- The hood ----

# The vehicle with the hood you look at. It is null if you can't reach the hood, or if it fell off.
# The car's big collision box is around the hood, so the raycast can't hit it. Instead we look for the box around its model
func get_hood_car() -> RigidBody3D:
	var vehicle = get_vehicle()
	if vehicle == null or not can_use_hands() or get_doll() != null or not vehicle.PARTS.has_part("Hood"):
		return null
	var hood = vehicle.HOOD.get_child(0) # The model turns when it opens, so you can also look at the open hood
	var eyes = hood.to_local(CAMERA.global_position)
	var end = hood.to_local(RAYCAST_VISION.to_global(RAYCAST_VISION.target_position))
	var point = hood.get_aabb().intersects_segment(eyes, end)
	if point == null:
		return null

	# On the Vespa the hood sits right outside the seats, so the closest one counts
	var is_behind_seat = eyes.distance_to(point) > eyes.distance_to(hood.to_local(RAYCAST_VISION.get_collision_point()))
	return null if RAYCAST_VISION.get_collider().is_in_group("Chair") and is_behind_seat else vehicle

# ---- The doll ----

# The doll you look at, while she holds on to a car or a friend's face. In a car you can only reach a face.
# She uses the same raycast as the things in the trunk, because the car's big collision box can be around her
func get_doll() -> RigidBody3D:
	if not STORAGE_RAY.is_colliding() or is_down or is_tazed or caught_by != null or _held_door != null or has_big_part():
		return null
	var body = STORAGE_RAY.get_collider()
	if not body.is_in_group("Doll") or not body.can_be_pulled_off():
		return null
	return body if not driving or body.state == body.ON_FACE else null

# It starts over if you let go of E or look away
func pull_off_doll(delta : float):
	var pulled_doll = get_doll()
	if pulled_doll == null or not Input.is_action_pressed("interact"):
		if _pull_timer > 0:
			RETICAL.fill = 0
		_pull_timer = 0.0
		return
	var pull_time = FACE_PULL_TIME if pulled_doll.state == pulled_doll.ON_FACE else PULL_TIME
	if _pull_timer < pull_time:
		_pull_timer = min(_pull_timer + delta, pull_time)
		RETICAL.fill = _pull_timer / pull_time
		if _pull_timer == pull_time:
			ask_to_pull_off.rpc_id(1, pulled_doll.get_path())

# On foot you have her in your hands. In a car there is no room for her, so you throw her out to your own side
@rpc("any_peer", "call_local")
func ask_to_pull_off(doll_path : NodePath):
	var pulled_doll = get_node_or_null(doll_path)
	if pulled_doll == null or not pulled_doll.can_be_pulled_off():
		return
	if driving:
		var side = seat.global_position - car.global_position
		pulled_doll.fly_off.rpc(car.linear_velocity + Vector3(side.x, 0, side.z) * 25 + Vector3.UP * 4) # So far that she has to crawl back
	else:
		take_part.rpc(doll_path)

# ---- Don's gate ----

# The gate you look at. It is null if it isn't locked anymore
func get_gate() -> Node3D:
	var body = RAYCAST_VISION.get_collider()
	if body == null or not body.is_in_group("Gate") or not can_use_hands():
		return null
	var gate = body.get_parent()
	return gate if gate.is_locked else null

# The key in your hand or on your belt. It is null if you don't have it
func get_key() -> RigidBody3D:
	for thing in belt + [carried]:
		if thing != null and thing.type == "Key":
			return thing
	return null

# Only the host answers this
@rpc("any_peer", "call_local")
func ask_to_unlock(gate_path : NodePath):
	var gate = get_node(gate_path)
	if not gate.is_locked:
		return
	if get_key() != null:
		unlock.rpc(gate_path)
	else:
		gate.rattle.rpc()

# It is unlocked for everyone, so nobody needs the key anymore
@rpc("any_peer", "call_local")
func unlock(gate_path : NodePath):
	get_node(gate_path).unlock()
	var key = get_key()
	if key == carried:
		lose_carried()
	else:
		belt[belt.find(key)] = null
	key.queue_free()
	INVENTORY_BAR.pop_up()

# ---- Selling a car ----

# Don's cash register, where you sell the car on the yellow lines (SellPlace.gd). It is null if you don't look at it
func get_sell_place() -> Area3D:
	var body = RAYCAST_VISION.get_collider()
	if body == null or not body.is_in_group("SellRegister") or not can_use_hands():
		return null
	return body.get_parent()

# ---- Cables between two batteries ----

func has_cables() -> bool:
	return carried != null and carried.type == "Cables"

# The vehicle with the battery you look at. It is null if you can't reach the battery, or if you have no cables for it
func get_battery_car() -> RigidBody3D:
	var vehicle = get_vehicle()
	if vehicle == null or not can_use_hands():
		return null
	if vehicle.cables == null and not has_cables():
		return null
	var battery = vehicle.PARTS.get_open_battery()
	if battery == null:
		return null

	# How close to the battery you look. The car's box is around the battery, so the raycast can't hit it
	var eyes = CAMERA.global_position
	var end = RAYCAST_VISION.to_global(RAYCAST_VISION.target_position)
	var closest = Geometry3D.get_closest_point_to_segment(battery.global_position, eyes, end)
	return vehicle if closest.distance_to(battery.global_position) < BATTERY_REACH else null

# Only the host answers this, so everyone agrees on where the cables are
@rpc("any_peer", "call_local")
func ask_to_use_cables(car_path : NodePath):
	var vehicle = get_node(car_path)
	if vehicle.PARTS.get_open_battery() == null:
		return
	if vehicle.cables != null:
		vehicle.remove_cables.rpc()
	elif not has_cables():
		return
	elif cables != null:
		connect_cables.rpc(car_path)
	else:
		take_cables.rpc(car_path)

@rpc("any_peer", "call_local")
func take_cables(car_path : NodePath):
	var vehicle = get_node(car_path)
	cables = CABLES.instantiate()
	cables.take(vehicle, self)
	vehicle.add_sibling(cables)

@rpc("any_peer", "call_local")
func connect_cables(car_path : NodePath):
	if cables != null:
		cables.connect_to(get_node(car_path))

func get_cables_text(vehicle : RigidBody3D) -> String:
	if vehicle.cables != null:
		return "PRESS (E) TO REMOVE CABLES"
	if cables != null:
		return "PRESS (E) TO CONNECT CABLES"
	return "PRESS (E) TO USE CABLES"

# Everything that hurts the player calls this
func take_damage(damage : float):
	health = max(health - damage, 0.0)

# ---- Death ----

# Everything that can kill you on foot also knocks you over, so only the people in a car have to fall out of it here
@rpc("call_local")
func die():
	let_go_of_door()
	if driving:
		fly_out_of_car(car.linear_velocity)
	drop_everything() # After you are out, so it doesn't fall inside the car
	if is_multiplayer_authority():
		DEATH_SCREEN.show()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _on_respawn_button_pressed():
	if is_dead: # Otherwise you pressed the button twice
		respawn.rpc(get_parent().get_random_color()) # Only you pick the color, so everyone gets the same

# You wake up where you started the game, with new rollerblades on your belt
@rpc("any_peer", "call_local")
func respawn(rollerblades_color : Color):
	health = MAX_HEALTH
	BODY.show()
	stand_up()
	_lying = 0.0
	velocity = Vector3.ZERO
	global_transform = START_PLACE
	network_position = global_position
	_relative_yaw = rotation.y
	_relative_pitch = 0
	CAMERA_POSITION.global_rotation = Vector3(0, _relative_yaw, 0)
	get_parent().give_rollerblades(self, rollerblades_color)
	put_away()
	if is_multiplayer_authority():
		DEATH_SCREEN.hide()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# The car calls this every time it crashes. The speed is in meters per second. Multiply by 3.6 to get km/h
func crash(crash_speed : float):
	take_damage(crash_speed * 3.6 * CRASH_DAMAGE)
	PLAYER_ANIMATION.crash()
	if doll != null:
		doll.shake_off(crash_speed)

# The car calls this when it crashes hard
func fly_out_of_car(crash_velocity : Vector3):
	leave_car()
	fall_down(crash_velocity)

	# Start on top of the car, so you don't get stuck inside it.
	# The position is at the feet, so move it back to get the stomach above the seat
	global_position = seat.global_position + Vector3.UP * 2.4 - velocity.normalized()

	# Fly a bit to your own side too, so you fall off the car if a tree is in the way
	var side = seat.global_position - car.global_position
	velocity += Vector3(side.x, 0, side.z) * 8
	network_position = global_position

# The car calls this when it drives into you. It runs on everyone's computer, but only your own decides if you are hit.
# A slow car just pushes you
func hit_by_car(new_car : RigidBody3D):
	var hit_velocity = new_car.linear_velocity
	if not is_multiplayer_authority() or driving or is_down or caught_by != null or hit_velocity.length() < SAFE_EXIT_SPEED:
		return
	if SKATING.rollerblades != null and hit_velocity.distance_to(velocity) < SAFE_EXIT_SPEED: # You roll along with it
		return

	_hit_by = new_car
	add_collision_exception_with(_hit_by)
	get_knocked_over(hit_velocity, hit_velocity.length())
	velocity.y = HIT_UP_SPEED
	new_car.CRASH_SOUNDS.hit_person.rpc()

# A car hit you, or you hit something on the rollerblades. The crash speed decides how much it hurts
func get_knocked_over(new_velocity : Vector3, crash_speed : float):
	take_damage(crash_speed * 3.6 * CRASH_DAMAGE)
	drop_part.rpc()
	if _is_crouching:
		_holding_crouch = false
		crouching(false)
	fall_down(new_velocity)
	# The position is at the feet, so move it up and back to get the stomach in front of what you hit
	global_position += Vector3.UP - new_velocity.normalized()

func fall_down(car_velocity : Vector3):
	is_down = true
	_has_landed = false
	_lying = 1.0
	_lie_timer = LIE_TIME
	_fall_start = global_position

	# Fly the same way as the car was moving, but flat
	velocity = Vector3(car_velocity.x, 0, car_velocity.z)
	_fly_yaw = atan2(-velocity.x, -velocity.z)
	_relative_yaw = _fly_yaw
	_relative_pitch = 0
	CAMERA.rotation.x = 0

func lie_down(delta : float):
	velocity += get_gravity() * delta * 1.4
	var old_velocity = velocity
	move_and_slide()
	if is_on_wall() and get_wall_normal() != Vector3.ZERO: # Sometimes Godot doesn't know which way the wall points
		bounce(old_velocity)
	if is_on_floor(): # After the move, because before it Godot still remembers the floor you stood on when you were hit
		_has_landed = true
		var brake = SLIDE_BRAKE
		if global_position.distance_to(_fall_start) > LONG_FALL:
			brake *= 4
		velocity = velocity.move_toward(Vector3(0, velocity.y, 0), brake * delta)

	# Lie still for a while, and then slowly stand up
	if velocity.length() < 0.5 and not is_dead:
		_lie_timer -= delta
	if _lie_timer <= 0:
		_lying = move_toward(_lying, 0.0, delta / STAND_UP_TIME)
	if _lying == 0:
		stand_up()

	lean_body()
	# The body is stunned, but you can still look around
	CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0)

func stand_up():
	is_down = false
	if _hit_by != null:
		remove_collision_exception_with(_hit_by)
		_hit_by = null

func lean_body():
	rotation = Vector3(deg_to_rad(-90) * _lying, _fly_yaw, 0)

# The policeman calls this on everyone's computer when he hits you with the tazer
func get_tazed():
	let_go_of_door()
	drop_part()
	if _is_crouching:
		_holding_crouch = false
		crouching(false)
	_tazed_timer = TAZED_TIME

# You are on your knees and can't move, but you can still look around
func kneel(delta : float):
	velocity += get_gravity() * delta
	velocity = velocity.move_toward(Vector3(0, velocity.y, 0), ACCELERATION * delta)
	move_and_slide()

# The policeman and the Thin One call this on everyone's computer when they grab you
func get_caught(policeman : CharacterBody3D):
	let_go_of_door()
	if has_big_part(): # You keep the small things in your hand
		drop_part()
	if driving:
		leave_car()
	if _is_crouching:
		_holding_crouch = false
		crouching(false)
	is_down = false
	_tazed_timer = 0.0
	velocity = Vector3.ZERO
	caught_by = policeman

# His ribs closed around you, so there is no body left until you respawn
func get_eaten():
	health = 0.0
	get_released()
	BODY.hide()

# He lets go when you are dead, or when a car hits him, and you fall over backwards
func get_released():
	caught_by = null
	scale = Vector3.ONE
	global_position += Vector3.UP * 0.3
	fall_down(global_basis.z * 2)

# You hang in his hands, and can't look away
func hang(delta : float):
	global_position = global_position.lerp(caught_by.get_hold_position(), 12 * delta)
	rotation = Vector3(0, caught_by.rotation.y + PI, 0)
	scale = Vector3.ONE * caught_by.get_victim_size()

	var direction = CAMERA.global_position.direction_to(caught_by.get_look_position())
	_relative_yaw = lerp_angle(_relative_yaw, atan2(-direction.x, -direction.z), 12 * delta)
	_relative_pitch = lerp_angle(_relative_pitch, asin(direction.y), 12 * delta)
	CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0)
	CAMERA.rotation.x = 0

# He holds your feet, and your head slides along the ground behind them
func be_dragged(delta : float):
	var feet = caught_by.get_hand_position()
	var up_body = feet.direction_to(caught_by.get_head_position())

	global_position = global_position.lerp(feet, 12 * delta)
	global_basis = Basis.looking_at(Vector3.UP.slide(up_body), up_body) # You lie on your back

	# You can't look further down than this, because then you see that your head is gone.
	# On the way up a hill you hang steeper, so there you have to look further up
	var lowest_pitch = max(deg_to_rad(18) + asin(-up_body.y) * 1.45, deg_to_rad(30))
	if caught_by.is_grabbing(): # First you only see him. When he drags you, you can look around
		_relative_yaw = lerp_angle(_relative_yaw, caught_by.rotation.y + PI, 12 * delta)
		_relative_pitch = lerp_angle(_relative_pitch, lowest_pitch, 12 * delta)
	else:
		_relative_pitch = max(_relative_pitch, lowest_pitch)
	CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0)
	CAMERA.rotation.x = 0
	CAMERA.position = CAMERA_POSITION.global_basis.inverse() * Vector3.UP * 0.2 # You lift your head a bit, so you see your body

# Light hit him, or you are dead, so he lets go of your feet
func get_dropped():
	var up_body = -caught_by.global_basis.z
	caught_by = null
	fall_down(up_body)
	network_position = global_position

# Bounces you off to the side of the tree, so you keep going into the forest instead of straight back
func bounce(old_velocity : Vector3):
	var wall = get_wall_normal()
	old_velocity.y = 0
	var direction = old_velocity.slide(wall).normalized() + wall * 0.3
	var speed = old_velocity.length() * BOUNCE_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

# You can get in through any door, but only out through the one you came in.
# The handbrake can be reached from both seats
# What you look at. A loose part counts before the seats, because it can lie right behind them
func get_body() -> CollisionObject3D:
	if PART_RAY.is_colliding() and not driving:
		return PART_RAY.get_collider()
	return RAYCAST_VISION.get_collider()

func can_interact() -> bool:
	if is_down or is_tazed or caught_by != null or is_reading or get_body() == null:
		return false
	if has_big_part() or is_storage_closest() or get_hood_car() != null or get_doll() != null:
		return false

	var body = get_body()
	if body.is_in_group("Part"):
		return not driving
	if driving:
		return body == door or body.is_in_group("Handbrake")
	return body.is_in_group("Chair") and body.owner.get_free_seat(body) != null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and (caught_by == null or is_dragged):
		if event is InputEventMouseMotion:
			_relative_yaw -= event.relative.x * sensitivity
			_relative_pitch -= event.relative.y * sensitivity
			_relative_pitch = clamp(_relative_pitch, deg_to_rad(-90), deg_to_rad(90))
			
			if not driving:
				CAMERA_POSITION.global_rotation.y = _relative_yaw
				CAMERA_POSITION.global_rotation.x = _relative_pitch
			else:
				_relative_yaw = clamp(_relative_yaw, deg_to_rad(-MAX_LOOK_BACK), deg_to_rad(MAX_LOOK_BACK))
			
			
			

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		follow_network(delta)
		return

	if is_dead and caught_by == null and not DEATH_SCREEN.visible: # The policeman lets go of you first
		die.rpc()
	hold_door(delta)
	put_on_part(delta)
	pull_off_doll(delta)
	SKATING.hold_take_off(delta)
	SKATING.check_grip()
	update_interact_text()
	update_handbrake_text()
	HEALTH_TEXT.text = str(ceili(health)) + " HP"
	STUN_BLUR.visible = is_down
	STUN_BLUR.modulate.a = _lying # Fades away while you stand up

	_is_sprinting = can_sprint()
	update_stamina(delta)
	move_head(delta)

	if is_down:
		lie_down(delta)
	elif is_dragged:
		be_dragged(delta)
	elif caught_by != null:
		hang(delta)
	elif is_tazed:
		kneel(delta)
	elif not driving:
		if _held_door != null:
			walk_to_door(delta)
		elif SKATING.rollerblades != null:
			SKATING.skate(delta)
		else:
			walk(delta)
	elif driving:
		sit_in_car()

func sit_in_car():
	# When the driver gets off the Vespa, the passenger moves to the front seat
	if is_driver and not door.is_in_group("Driver"):
		let_go_of_door()
		door = car.DRIVER_SEAT
		seat = door.get_parent().get_node("seat_pos")

	rotation = seat.global_rotation
	position = seat.global_position
	CAMERA_POSITION.global_basis = (seat.global_basis * Basis(Vector3.UP, _relative_yaw))
	CAMERA.rotation.x = _relative_pitch

# Add the gravity.
func fall(delta : float):
	if velocity.y > 0:
		velocity += get_gravity() * delta * JUMP_GRAVITY
	elif not is_on_floor():
		velocity += get_gravity() * delta * FALL_GRAVITY

func walk(delta : float):
	fall(delta)
	jump(delta)

	# Get the input direction and handle the movement/deceleration.
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	var direction = Vector3(input_dir.x, 0, input_dir.y)
	direction = direction.rotated(Vector3.UP, _relative_yaw)
	direction = direction.normalized()

	var new_velocity = direction * get_speed()
	new_velocity.y = velocity.y
	var acceleration = ACCELERATION if is_on_floor() else AIR_ACCELERATION
	velocity = velocity.move_toward(new_velocity, acceleration * delta)

	var was_in_air = not is_on_floor()
	var fall_speed = -velocity.y
	move_and_slide()

	if is_on_floor():
		_walk_distance += velocity.length() * delta
		if was_in_air:
			_land_dip = clamp(fall_speed * 0.05, 0.0, 0.5)

func jump(delta : float):
	_floor_timer -= delta
	_jump_timer -= delta
	if is_on_floor():
		_floor_timer = JUMP_HELP_TIME
	if Input.is_action_just_pressed("jump"):
		_jump_timer = JUMP_HELP_TIME

	if _jump_timer > 0 and _floor_timer > 0 and not _is_crouching and not _is_breathless:
		velocity.y = JUMP_VELOCITY
		_stamina -= JUMP_STAMINA
		_jump_timer = 0
		_floor_timer = 0
		PLAYER_SOUNDS.jump.rpc()

func get_speed() -> float:
	if _is_breathless:
		return SPEED_BREATHLESS
	if _is_crouching:
		return SPEED_CROUCH
	if _is_sprinting:
		return SPEED_SPRINT
	return SPEED_DEFAULT

# You can only sprint forwards
func can_sprint() -> bool:
	if driving or is_down or is_tazed or caught_by != null or _is_crouching or _is_breathless or SKATING.vehicle != null:
		return false
	return Input.is_action_pressed("sprint") and Input.get_axis("forward", "back") < 0

func update_stamina(delta : float):
	var stamina_use = SKATING.stamina_use # Uphill on the rollerblades
	SKATING.stamina_use = 0.0 # It gets a new number each time you push. Otherwise it would continue after you take them off
	if _is_sprinting:
		stamina_use += 1.0
	if stamina_use > 0:
		_stamina -= stamina_use * delta
	else:
		_stamina += STAMINA_REGAIN * delta
	_stamina = clamp(_stamina, 0.0, MAX_STAMINA)

	# When it runs out, you have to wait until the meter is half full
	if _stamina == 0:
		_is_breathless = true
	elif _stamina > MAX_STAMINA / 2:
		_is_breathless = false

	STAMINA_METER.visible = not driving and _stamina < MAX_STAMINA
	STAMINA_METER.value = _stamina / MAX_STAMINA * 100
	STAMINA_METER.self_modulate = Color.RED if _is_breathless else Color.WHITE

# Moves the camera a little when you walk, land and breathe
func move_head(delta : float):
	_land_dip = move_toward(_land_dip, 0.0, delta)

	var head = Vector3.ZERO
	if not driving and not is_down:
		if is_on_floor() and SKATING.rollerblades == null:
			var bob = BOB_SIZE * velocity.length()
			head.y = sin(_walk_distance * BOB_PER_METER) * bob
			head.x = sin(_walk_distance * BOB_PER_METER / 2) * bob # Once to each side for every two steps
		if _is_breathless:
			head.y += sin(Time.get_ticks_msec() * 0.005) * 0.06
		head.y -= _land_dip
	if _tazed_timer > TAZED_TIME - 1.5: # The electricity shakes you
		head += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.01

	CAMERA.position = CAMERA.position.lerp(head, 12 * delta)
	_kneel_depth = lerp(_kneel_depth, KNEEL_DEPTH if _tazed_timer > 1 else 0.0, 12 * delta) # You stand up in the last second
	if is_tazed: # Straight down, no matter where you look
		CAMERA.position = head + CAMERA_POSITION.global_basis.inverse() * Vector3.DOWN * _kneel_depth
	if _held_door != null:
		CAMERA.position = get_climb_offset()
	var is_fast = _is_sprinting or (SKATING.rollerblades != null and not driving and velocity.length() > SPEED_SPRINT)
	CAMERA.fov = lerp(CAMERA.fov, FOV_SPRINT if is_fast else FOV_DEFAULT, 6 * delta)

func update_interact_text():
	update_use_text()
	if SKATING.can_hold_on(): # On its own line, because you can often use E on the same place
		var hold_text = "HOLD (LEFT CLICK) TO HOLD ON"
		if INTERACT_TEXT.visible and INTERACT_TEXT.text != "":
			hold_text = INTERACT_TEXT.text + "\n" + hold_text
		INTERACT_TEXT.text = hold_text
		INTERACT_TEXT.visible = true

func update_use_text():
	if is_reading:
		INTERACT_TEXT.visible = BOOK.help_text != ""
		INTERACT_TEXT.text = BOOK.help_text
		return

	INTERACT_TEXT.visible = true
	if _place != null:
		INTERACT_TEXT.text = "HOLD (E)"
		return
	if get_doll() != null:
		INTERACT_TEXT.text = "HOLD (E) TO PULL HER OFF"
		return
	var battery_car = get_battery_car()
	if battery_car != null:
		INTERACT_TEXT.text = get_cables_text(battery_car)
		return
	if not can_interact() and get_gate() != null:
		INTERACT_TEXT.text = "PRESS (E) TO UNLOCK" if get_key() != null else "LOCKED. FIND THE KEY"
		return
	if not can_interact() and get_sell_place() != null:
		INTERACT_TEXT.text = get_sell_place().get_text()
		return
	if not can_interact() and get_storage() != null:
		INTERACT_TEXT.text = get_storage_text()
		return
	var hood_car = get_hood_car()
	if hood_car != null:
		INTERACT_TEXT.text = "PRESS (E) TO CLOSE HOOD" if hood_car.switches["Open hood"] else "PRESS (E) TO OPEN HOOD"
		return
	if has_big_part() or cables != null:
		INTERACT_TEXT.text = "PRESS (G) TO DROP"
		return
	if not can_interact() and SKATING.can_put_on():
		INTERACT_TEXT.text = "PRESS (E) TO PUT ON"
		return
	if SKATING.can_take_off():
		INTERACT_TEXT.text = "HOLD (E) TO TAKE OFF"
		return

	INTERACT_TEXT.visible = _held_door == null and can_interact()
	if INTERACT_TEXT.visible:
		var body = get_body()
		var only_press = body.is_in_group("Handbrake") or body.is_in_group("Part")
		INTERACT_TEXT.text = "PRESS (E)" if only_press else "HOLD (E)"

func update_handbrake_text():
	HANDBRAKE_TEXT.visible = driving and not is_reading # The book shows the same
	if driving:
		# Red when the handbrake is on
		HANDBRAKE_TEXT.self_modulate = Color.RED if car.handbrake_on else Color.DIM_GRAY

func uncrouch_check():
	if CROUCH_SHAPECAST.is_colliding() == false:
		crouching(false)
	if CROUCH_SHAPECAST.is_colliding() == true :
		await get_tree().create_timer(0.1).timeout
		print_debug("Trying to uncrouch")
		if _holding_crouch == false:
			uncrouch_check()

func crouching(state : bool):
	match state:
		true:
			ANIMATION_PLAYER.play("Crouch", 0, CROUCH_ANIMATION_SPEED)
			_is_crouching = true
		false:
			ANIMATION_PLAYER.play("Crouch", 0, -CROUCH_ANIMATION_SPEED, true)
			_is_crouching = false
