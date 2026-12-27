extends CharacterBody3D

const SPEED_DEFAULT = 5.0
const JUMP_VELOCITY = 4.5
const SPEED_CROUCH = 2.0
const CROUCH_ANIMATION_SPEED = 3.0


var _speed : float
var _is_crouching : bool = false
var _holding_crouch : bool = false

var _relative_pitch: float
var _relative_yaw : float
@export var seat : Marker3D

@export var sensitivity : float = 0.005
@export var driving : bool = false

@onready var CAMERA_POSITION := $Neck
@onready var CAMERA := $Neck/Camera3D
@onready var ANIMATION_PLAYER = $AnimationPlayer
@onready var CROUCH_SHAPECAST = $ShapeCast3D
@onready var RAYCAST_VISION = $Neck/Camera3D/RayCast3D

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

	if not driving:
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
		if RAYCAST_VISION.is_colliding():
			var body = RAYCAST_VISION.get_collider()
			print_debug(RAYCAST_VISION.get_collider())
			if body.is_in_group("Chair"):
				if not driving:
					crouching(false)
					ANIMATION_PLAYER.play("RESET")
					seat = body.get_parent().get_node("seat_pos")
					_relative_yaw = 0
					# global_rotation = seat.global_rotation
					self.set_collision_mask_value(1, false)
					self.set_collision_mask_value(3, true)
					self.set_collision_layer_value(1, false)
					self.set_collision_layer_value(3, true)
					driving = true
				elif driving:
					seat = body.get_parent().get_node("out_of_car_pos")
					self.set_collision_mask_value(1, true)
					self.set_collision_mask_value(3, false)
					self.set_collision_layer_value(1, true)
					self.set_collision_layer_value(3, false)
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
					driving = false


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
			
			
			

func _ready():
	_speed = SPEED_DEFAULT

func _physics_process(delta: float) -> void:
	if not driving:
		# Add the gravity.
		if not is_on_floor():
			velocity += get_gravity() * delta * 1.4

		# Handle jump.
		if Input.is_action_just_pressed("jump") and is_on_floor() and _is_crouching == false:
			velocity.y = JUMP_VELOCITY

		# Get the input direction and handle the movement/deceleration.
		var input_dir := Input.get_vector("left", "right", "forward", "back")
		var direction = Vector3(input_dir.x, 0, input_dir.y)
		direction = direction.rotated(Vector3.UP, _relative_yaw)
		direction = direction.normalized()
		if direction:
			velocity.x = direction.x * _speed
			velocity.z = direction.z * _speed
		else:
			velocity.x = move_toward(velocity.x, 0, _speed)
			velocity.z = move_toward(velocity.z, 0, _speed)

		move_and_slide()
	elif driving:
		rotation = seat.global_rotation
		position = seat.global_position
		CAMERA_POSITION.global_basis = (seat.global_basis * Basis(Vector3.UP, _relative_yaw))
		
		CAMERA.rotation.x = _relative_pitch
		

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
			_speed = SPEED_CROUCH
			_is_crouching = true
		false:
			ANIMATION_PLAYER.play("Crouch", 0, -CROUCH_ANIMATION_SPEED, true)
			_speed = SPEED_DEFAULT
			_is_crouching = false
