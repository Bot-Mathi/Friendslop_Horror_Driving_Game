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
const MAX_FLY_SPEED = 15.0 # So you don't fly too far away from the car
const SLIDE_BRAKE = 12.0 # How fast you stop sliding on the ground after a crash
const LIE_TIME = 1.5 # Seconds you lie still before you start to stand up
const STAND_UP_TIME = 2.0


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
var is_driver : bool = false # The driver sits on the left, the passenger on the right

var is_down : bool = false # Thrown out of the car, and not standing yet
var _lying : float = 0.0 # 1 is flat on the stomach, 0 is standing
var _lie_timer : float = 0.0
var _fly_yaw : float = 0.0 # The way the body points while you are down

@export var sensitivity : float = 0.005
@export var driving : bool = false

@onready var CAMERA_POSITION := $Neck
@onready var CAMERA := $Neck/Camera3D
@onready var ANIMATION_PLAYER = $AnimationPlayer
@onready var CROUCH_SHAPECAST = $ShapeCast3D
@onready var RAYCAST_VISION = $Neck/Camera3D/RayCast3D
@onready var INTERACT_TEXT = $UserInterface/InteractText
@onready var CAR_METER = $UserInterface/CarMeter
@onready var SPEED_TEXT = $UserInterface/CarMeter/SpeedText
@onready var HANDBRAKE_TEXT = $UserInterface/HandbrakeText
@onready var STUN_BLUR = $UserInterface/StunBlur
@onready var STAMINA_METER = $UserInterface/StaminaMeter

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

	if not driving and not is_down:
		# Crouch Logic
		if event.is_action_pressed("crouch"): # Hold to Crouch
			_holding_crouch = true
			if _is_crouching == false:
				crouching(true)
		if event.is_action_released("crouch"): # Release to uncrouch
			_holding_crouch = false
			if CROUCH_SHAPECAST.is_colliding() == false:
				crouching(false)
			elif CROUCH_SHAPECAST.is_colliding() == true:
				uncrouch_check()
			
	if event.is_action_pressed("interact"):
		if can_interact():
			var body = RAYCAST_VISION.get_collider()
			print_debug(RAYCAST_VISION.get_collider())
			if not driving:
				crouching(false)
				ANIMATION_PLAYER.play("RESET")
				seat = body.get_parent().get_node("seat_pos")
				_relative_yaw = 0
				velocity = Vector3.ZERO
				# global_rotation = seat.global_rotation
				self.set_collision_mask_value(1, false)
				self.set_collision_mask_value(3, true)
				driving = true
				door = body
				car = body.owner
				is_driver = body.is_in_group("Driver")
				if is_driver:
					car.driving = true
				car.get_node("Damage").big_crash.connect(fly_out_of_car)
			elif driving:
				leave_car()
				seat = body.get_parent().get_node("out_of_car_pos")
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

func leave_car():
	self.set_collision_mask_value(1, true)
	self.set_collision_mask_value(3, false)
	driving = false
	if is_driver:
		car.driving = false
	car.get_node("Damage").big_crash.disconnect(fly_out_of_car)

# The car calls this when it crashes hard
func fly_out_of_car(crash_velocity : Vector3):
	leave_car()
	is_down = true
	_lying = 1.0
	_lie_timer = LIE_TIME

	# Fly the same way as the car was moving, but flat
	velocity = Vector3(crash_velocity.x, 0, crash_velocity.z).limit_length(MAX_FLY_SPEED)
	_fly_yaw = atan2(-velocity.x, -velocity.z)
	_relative_yaw = _fly_yaw
	_relative_pitch = 0
	CAMERA.rotation.x = 0

	# Start on top of the car, so you don't get stuck inside it.
	# The position is at the feet, so move it back to get the stomach above the seat
	global_position = seat.global_position + Vector3.UP * 2.4 - velocity.normalized()

	# Fly a bit to your own side too, so you fall off the car if a tree is in the way
	var side = seat.global_position - car.global_position
	velocity += Vector3(side.x, 0, side.z) * 8

func lie_down(delta : float):
	velocity += get_gravity() * delta * 1.4
	if is_on_floor():
		velocity = velocity.move_toward(Vector3(0, velocity.y, 0), SLIDE_BRAKE * delta)
	move_and_slide()

	# Lie still for a while, and then slowly stand up
	if velocity.length() < 0.5:
		_lie_timer -= delta
	if _lie_timer <= 0:
		_lying = move_toward(_lying, 0.0, delta / STAND_UP_TIME)
	if _lying == 0:
		is_down = false

	rotation = Vector3(deg_to_rad(-90) * _lying, _fly_yaw, 0)
	# The body is stunned, but you can still look around
	CAMERA_POSITION.global_rotation = Vector3(_relative_pitch, _relative_yaw, 0)

# You can get in through any door, but only out through the one you came in
func can_interact() -> bool:
	if is_down or RAYCAST_VISION.is_colliding() == false:
		return false

	var body = RAYCAST_VISION.get_collider()
	if driving:
		return body == door
	return body.is_in_group("Chair")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseMotion:
			_relative_yaw -= event.relative.x * sensitivity
			_relative_pitch -= event.relative.y * sensitivity
			_relative_pitch = clamp(_relative_pitch, deg_to_rad(-90), deg_to_rad(90))
			
			if not driving:
				CAMERA_POSITION.global_rotation.y = _relative_yaw
				CAMERA_POSITION.global_rotation.x = _relative_pitch
			else:
				_relative_yaw = clamp(_relative_yaw, deg_to_rad(-90), deg_to_rad(90))
			
			
			

func _physics_process(delta: float) -> void:
	INTERACT_TEXT.visible = can_interact()
	update_car_meter()
	STUN_BLUR.visible = is_down
	STUN_BLUR.modulate.a = _lying # Fades away while you stand up

	_is_sprinting = can_sprint()
	update_stamina(delta)
	move_head(delta)

	if is_down:
		lie_down(delta)
	elif not driving:
		walk(delta)
	elif driving:
		rotation = seat.global_rotation
		position = seat.global_position
		CAMERA_POSITION.global_basis = (seat.global_basis * Basis(Vector3.UP, _relative_yaw))
		
		CAMERA.rotation.x = _relative_pitch
		

func walk(delta : float):
	# Add the gravity.
	if velocity.y > 0:
		velocity += get_gravity() * delta * JUMP_GRAVITY
	elif not is_on_floor():
		velocity += get_gravity() * delta * FALL_GRAVITY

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
	if driving or is_down or _is_crouching or _is_breathless:
		return false
	return Input.is_action_pressed("sprint") and Input.get_axis("forward", "back") < 0

func update_stamina(delta : float):
	if _is_sprinting:
		_stamina -= delta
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
		if is_on_floor():
			var bob = BOB_SIZE * velocity.length()
			head.y = sin(_walk_distance * BOB_PER_METER) * bob
			head.x = sin(_walk_distance * BOB_PER_METER / 2) * bob # Once to each side for every two steps
		if _is_breathless:
			head.y += sin(Time.get_ticks_msec() * 0.005) * 0.06
		head.y -= _land_dip

	CAMERA.position = CAMERA.position.lerp(head, 12 * delta)
	CAMERA.fov = lerp(CAMERA.fov, FOV_SPRINT if _is_sprinting else FOV_DEFAULT, 6 * delta)

func update_car_meter():
	CAR_METER.visible = driving
	HANDBRAKE_TEXT.visible = driving
	if driving:
		var damage = car.get_node("Damage")
		CAR_METER.value = damage.health / damage.max_health * 100
		# Green when the car is fine, and red when it is almost broken
		CAR_METER.self_modulate = Color.RED.lerp(Color.GREEN, CAR_METER.value / 100)
		# The car's speed is in meters per second. Multiply by 3.6 to get km/h
		SPEED_TEXT.text = str(roundi(car.linear_velocity.length() * 3.6)) + " km/h"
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
