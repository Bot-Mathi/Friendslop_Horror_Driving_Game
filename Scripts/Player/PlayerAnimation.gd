extends Node

# Picks the animation that fits what the player is doing.
# On foot you only see your hands, and the body is just a shadow on the ground.
# In the car, or when you are thrown out of it, you see your real body, but not your own head

const WALK_LENGTH = 4.2 # Walk and Run move you this many meters each time they play. It fits the head bob
const BLEND_TIME = 0.2 # Seconds it takes to change from one animation to the next
const REACH_TIME = 0.6 # Seconds the hand needs from the wheel to the handbrake when you look quickly. Higher is slower

var _reach : float = 0.0 # 0 is the right hand on the wheel, 1 is on the handbrake

@onready var PLAYER = get_parent()
@onready var BODY = $"../Body"
@onready var BODY_MODEL = $"../Body/Skeleton/Skeleton3D/Body_Model"
@onready var SKELETON = $"../Body/Skeleton/Skeleton3D"
@onready var HEAD_MODEL = $"../Body/Skeleton/Skeleton3D/Head_Model"
@onready var BODY_ANIMATION = $"../Body/AnimationPlayer"
@onready var HANDS = $"../Neck/Camera3D/Hands"
@onready var HANDS_ANIMATION = $"../Neck/Camera3D/Hands/AnimationPlayer"

func _ready():
	HEAD_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	BODY_ANIMATION.mixer_applied.connect(move_to_handbrake) # Runs each time the animation has moved the body

func _process(delta: float) -> void:
	_reach = move_toward(_reach, get_reach(), delta / REACH_TIME)

	var on_foot = not PLAYER.driving and not PLAYER.is_down
	HANDS.visible = on_foot
	if on_foot:
		BODY_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		BODY.global_rotation = Vector3(0, PLAYER._relative_yaw, 0)
		walk()
	else:
		BODY_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if PLAYER.is_down:
			BODY.global_rotation = Vector3(0, PLAYER._fly_yaw, 0)
			lie_down()
		else:
			BODY.rotation = Vector3.ZERO
			if PLAYER._held_door != null:
				climb(BODY_ANIMATION, "GetOut")
			else:
				sit()

func walk():
	var speed = PLAYER.velocity.length()
	var animation = "Idle"
	if PLAYER._floor_timer < 0:
		animation = "Jump"
	elif speed > 0.3:
		animation = "Run" if PLAYER._is_sprinting else "Walk"

	# Walk and Run follow your speed, and play backwards when you walk backwards
	var animation_speed = 1.0
	if animation == "Walk" or animation == "Run":
		animation_speed = speed / WALK_LENGTH
		if Input.get_axis("forward", "back") > 0:
			animation_speed *= -1
	if PLAYER._held_door != null:
		climb(HANDS_ANIMATION, "GetIn")
	else:
		HANDS_ANIMATION.play(animation, BLEND_TIME, animation_speed)

	# Only the body has crouch animations
	if PLAYER._is_crouching:
		animation = "CrouchWalk" if speed > 0.3 else "Crouch"
	BODY_ANIMATION.play(animation, BLEND_TIME, animation_speed)

# Climbs in or out of the car while you hold E.
# The speed is 0, because the timer decides the time. The animations are 1 second long
func climb(animation_player : AnimationPlayer, animation : String):
	animation += "Left" if PLAYER._held_door.is_in_group("Driver") else "Right"
	animation_player.play(animation, BLEND_TIME, 0)
	animation_player.seek(PLAYER._door_timer / PLAYER.DOOR_TIME)

func lie_down():
	if PLAYER._lying < 1:
		BODY_ANIMATION.play("StandUp", BLEND_TIME)
		BODY_ANIMATION.seek((1 - PLAYER._lying) * PLAYER.STAND_UP_TIME)
	elif PLAYER.is_on_floor() or BODY_ANIMATION.current_animation == "Lie": # Stay down when you have landed
		BODY_ANIMATION.play("Lie", BLEND_TIME)
	else:
		BODY_ANIMATION.play("Fly", BLEND_TIME)

func sit():
	# Let the crash finish before the hands go back to the wheel
	if BODY_ANIMATION.current_animation == "Crash":
		return

	if PLAYER.is_driver:
		# The speed is 0, because the steering wheel decides the time
		BODY_ANIMATION.play("Drive", BLEND_TIME, 0)
		BODY_ANIMATION.seek(get_steering_time())
	else:
		BODY_ANIMATION.play("Sit", BLEND_TIME)

# Drive, HandbrakeOn and HandbrakeOff are 2 seconds long.
# 0 is all the way to the left, 1 is straight, and 2 is all the way to the right
func get_steering_time() -> float:
	return 1 - PLAYER.car.STEERING_WHEEL.rotation_degrees.z / PLAYER.car.max_wheel_turn

# How far the right hand should be on the way from the wheel to the handbrake
func get_reach() -> float:
	if not PLAYER.driving or not PLAYER.is_driver or PLAYER._held_door != null or BODY_ANIMATION.current_animation == "Crash":
		return 0.0
	if PLAYER.car.handbrake_held:
		return 1.0

	# The hand follows your eyes, so when you look down slowly, it also moves slowly
	var to_lever = PLAYER.CAMERA.global_position.direction_to(PLAYER.car.HANDBRAKE_LEVER.global_position)
	var looking = -PLAYER.CAMERA.global_basis.z
	return smoothstep(0.55, 0.9, looking.dot(to_lever)) # 1 is right at the lever, 0 is to the side

# Moves the body from the animation it is playing towards the handbrake animations. _reach decides how far
func move_to_handbrake():
	if _reach == 0:
		return

	var lever_on = inverse_lerp(10.0, 50.0, PLAYER.car.HANDBRAKE_LEVER.rotation_degrees.x) # The angles are from car.gd
	var on = BODY_ANIMATION.get_animation("HandbrakeOn")
	var off = BODY_ANIMATION.get_animation("HandbrakeOff")
	for track in on.get_track_count():
		var bone = SKELETON.find_bone(on.track_get_path(track).get_subname(0))
		if on.track_get_type(track) == Animation.TYPE_POSITION_3D: # Only the hips move, and they are the same in both
			var position = on.position_track_interpolate(track, get_steering_time())
			SKELETON.set_bone_pose_position(bone, SKELETON.get_bone_pose_position(bone).lerp(position, _reach))
		elif on.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var on_pose = on.rotation_track_interpolate(track, get_steering_time())
			var off_pose = off.rotation_track_interpolate(track, get_steering_time())
			var pose = off_pose.slerp(on_pose, lever_on)
			SKELETON.set_bone_pose_rotation(bone, SKELETON.get_bone_pose_rotation(bone).slerp(pose, _reach))

# The hands go up in front of your face when the car hits something
func crash():
	BODY_ANIMATION.play("Crash", 0.05)
