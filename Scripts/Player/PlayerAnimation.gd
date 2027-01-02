extends Node

# Picks the animation that fits what the player is doing.
# On foot you only see your hands, and the body is just a shadow on the ground.
# In the car, or when you are thrown out of it or a policeman gets you, you see your real body, but not your own head.
# You always see the whole body of your friends

const WALK_LENGTH = 4.2 # Walk and Run move you this many meters each time they play. It fits the head bob
const BLEND_TIME = 0.2 # Seconds it takes to change from one animation to the next
const REACH_TIME = 0.6 # Seconds the hand needs from the wheel to the handbrake when you look quickly. Higher is slower
const MAX_HEAD_PITCH = 50.0 # How many degrees your friends' heads turn up and down
const MAX_HEAD_YAW = 75.0 # The same, but to the sides
const VESPA_ANIMATIONS = preload("res://Scenes/Player/VespaAnimations.tres")
const SKATING_ANIMATIONS = preload("res://Scenes/Player/SkatingAnimations.tres")
const HOLD_BOOK = preload("res://Scenes/Player/HoldBook.tres") # A pose with both hands on the book
const HOLD_THING = preload("res://Scenes/Player/HoldThing.tres") # Only the right arm, with something in the hand

var _reach : float = 0.0 # 0 is the right hand on the wheel, 1 is on the handbrake
var _head_turn : Vector3 # Which way the head is turned. x is up and down, and y is to the sides

@onready var PLAYER = get_parent()
@onready var BODY = $"../Body"
@onready var SKELETON = $"../Body/Skeleton/Skeleton3D"
@onready var PERSON = Network.get_person(get_multiplayer_authority()) # "Beanie", "Raincoat" or "Worker"
@onready var BODY_MODEL = SKELETON.get_node(PERSON + "_Body")
@onready var HEAD_MODEL = SKELETON.get_node(PERSON + "_Head")
@onready var BODY_ANIMATION = $"../Body/AnimationPlayer"
@onready var HANDS = $"../Neck/Camera3D/Hands"
@onready var HANDS_ANIMATION = $"../Neck/Camera3D/Hands/AnimationPlayer"

# The rope belt has three loops where the small things hang. Friends see the hand on your body, and you see your own hands
@onready var BELT = $"../Body/Skeleton/Skeleton3D/Belt"
@onready var SLOTS = [BELT.get_node("Slot1"), BELT.get_node("Slot2"), BELT.get_node("Slot3")]
@onready var HAND = $"../Neck/Camera3D/Hands/Skeleton/Skeleton3D/Hand/Fist" if is_multiplayer_authority() else $"../Body/Skeleton/Skeleton3D/Hand/Fist"

func _ready():
	BODY.show_person(PERSON)
	HANDS.show_person(PERSON)
	if is_multiplayer_authority():
		HEAD_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	BODY_ANIMATION.add_animation_library("Vespa", VESPA_ANIMATIONS)
	BODY_ANIMATION.add_animation_library("Skating", SKATING_ANIMATIONS)
	BODY_ANIMATION.mixer_applied.connect(move_to_handbrake) # Runs each time the animation has moved the body
	BODY_ANIMATION.mixer_applied.connect(hold_book)
	BODY_ANIMATION.mixer_applied.connect(carry_part.bind(SKELETON))
	HANDS_ANIMATION.mixer_applied.connect(carry_part.bind($"../Neck/Camera3D/Hands/Skeleton/Skeleton3D"))
	BODY_ANIMATION.mixer_applied.connect(reach_for_vehicle.bind(SKELETON))
	HANDS_ANIMATION.mixer_applied.connect(reach_for_vehicle.bind($"../Neck/Camera3D/Hands/Skeleton/Skeleton3D"))
	if not is_multiplayer_authority():
		BODY_ANIMATION.mixer_applied.connect(turn_head) # You can't see your own head, so only your friends need this

func _process(delta: float) -> void:
	_reach = move_toward(_reach, get_reach(), delta / REACH_TIME)
	_head_turn = _head_turn.lerp(get_head_turn(), PLAYER.NETWORK_SMOOTHING * delta)

	var on_foot = not PLAYER.driving and not PLAYER.is_down and PLAYER.caught_by == null and not PLAYER.is_tazed
	var only_hands = on_foot and is_multiplayer_authority()
	HANDS.visible = only_hands or is_lighting() # You can still use your flashlight
	BELT.visible = not only_hands
	BODY_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if only_hands else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	BODY.position.y = PLAYER.SKATING.HEIGHT if on_foot and PLAYER.SKATING.rollerblades != null else 0.0
	if on_foot:
		var body_yaw = PLAYER._relative_yaw
		if PLAYER.SKATING.vehicle != null: # The body turns to your hand, and you can look around
			body_yaw = PLAYER.SKATING.get_hand_yaw()
		var yaw = lerp_angle(BODY.global_rotation.y, body_yaw, PLAYER.NETWORK_SMOOTHING * delta)
		BODY.global_rotation = Vector3(0, yaw, 0)
		if PLAYER.SKATING.rollerblades != null and PLAYER._held_door == null:
			skate()
		else:
			walk()
	else:
		if PLAYER.is_down:
			BODY.global_rotation = Vector3(0, PLAYER._fly_yaw, 0)
			lie_down()
		elif PLAYER.is_dragged:
			BODY.rotation = Vector3.ZERO
			# There isn't much room in the car door, so you only wiggle a little until you are out
			BODY_ANIMATION.play("Dragged" if PLAYER.caught_by._door == null else "policeman_caught", BLEND_TIME)
			HANDS_ANIMATION.play("Idle", BLEND_TIME)
		elif PLAYER.caught_by != null:
			BODY.rotation = Vector3.ZERO
			BODY_ANIMATION.play("policeman_caught", BLEND_TIME)
		elif PLAYER.is_tazed: # The body stays where it is, even if you look around
			BODY_ANIMATION.play("Tazed", BLEND_TIME)
		else:
			BODY.rotation = Vector3.ZERO
			if PLAYER._held_door != null and not is_on_vespa():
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
		if PLAYER.velocity.rotated(Vector3.UP, -PLAYER._relative_yaw).z > 0.5: # More than 0 is backwards
			animation_speed *= -1
	if PLAYER._held_door != null:
		climb(HANDS_ANIMATION, "GetIn")
	else:
		HANDS_ANIMATION.play(animation, BLEND_TIME, animation_speed)

	# Only the body has crouch animations
	if PLAYER._is_crouching:
		animation = "CrouchWalk" if speed > 0.3 else "Crouch"
	BODY_ANIMATION.play(animation, BLEND_TIME, animation_speed)

func skate():
	var animation_speed = PLAYER.SKATING.SPRINT if PLAYER._is_sprinting else 1.0
	HANDS_ANIMATION.play("Walk" if PLAYER.SKATING.is_pushing else "Idle", BLEND_TIME, animation_speed)
	if PLAYER._floor_timer < 0:
		BODY_ANIMATION.play("Jump", BLEND_TIME)
	elif PLAYER._is_crouching:
		BODY_ANIMATION.play("Crouch", BLEND_TIME)
	else:
		BODY_ANIMATION.play("Skating/Push" if PLAYER.SKATING.is_pushing else "Skating/Roll", BLEND_TIME, animation_speed)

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
	elif PLAYER._has_landed:
		play_both("Land", "Lie", 0.05)
	elif BODY_ANIMATION.assigned_animation in ["Dragged", "policeman_caught"]: # You just fall when a monster lets go of you
		BODY_ANIMATION.play("Fly", BLEND_TIME)
	else:
		play_both("Thrown", "Fly", 0.0)

# Plays the first animation once, and then the next one until something else happens
func play_both(first : String, next : String, blend_time : float):
	if not BODY_ANIMATION.assigned_animation in [first, next]:
		BODY_ANIMATION.play(first, blend_time)
	elif not BODY_ANIMATION.is_playing():
		BODY_ANIMATION.play(next)

func sit():
	# Let the crash finish before the hands go back to the wheel
	if is_crashing():
		return

	var vehicle = "Vespa/" if is_on_vespa() else "" # The Vespa has its own animations with the same names
	if PLAYER.is_driver:
		# The speed is 0, because the steering wheel decides the time
		BODY_ANIMATION.play(vehicle + "Drive", BLEND_TIME, 0)
		BODY_ANIMATION.seek(get_steering_time())
	else:
		BODY_ANIMATION.play(vehicle + "Sit", BLEND_TIME)

func is_on_vespa() -> bool:
	return PLAYER.driving and PLAYER.car.is_in_group("Vespa")

func is_crashing() -> bool:
	return BODY_ANIMATION.current_animation.contains("Crash")

# Drive, HandbrakeOn and HandbrakeOff are 2 seconds long.
# 0 is all the way to the left, 1 is straight, and 2 is all the way to the right
func get_steering_time() -> float:
	return 1 - PLAYER.car.wheel_turn

# How far the right hand should be on the way from the wheel to the handbrake
func get_reach() -> float:
	if not PLAYER.driving or not PLAYER.is_driver or PLAYER._held_door != null or PLAYER.is_reading or is_crashing():
		return 0.0
	if is_on_vespa(): # It has no lever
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

# Moves the arms from the steering wheel to the book, and back again. The legs keep sitting
func hold_book():
	var raised = PLAYER.BOOK.raised # 0 is no book, 1 is right in front of you
	if raised == 0:
		return

	for track in HOLD_BOOK.get_track_count():
		var bone = SKELETON.find_bone(HOLD_BOOK.track_get_path(track).get_subname(0))
		if HOLD_BOOK.track_get_type(track) == Animation.TYPE_POSITION_3D: # Only the hips move
			var position = HOLD_BOOK.position_track_interpolate(track, 0)
			SKELETON.set_bone_pose_position(bone, SKELETON.get_bone_pose_position(bone).lerp(position, raised))
		else:
			var pose = HOLD_BOOK.rotation_track_interpolate(track, 0)
			SKELETON.set_bone_pose_rotation(bone, SKELETON.get_bone_pose_rotation(bone).slerp(pose, raised))

# Moves both arms forward when you carry a part or the cables. The pose is from the Drive animation, where they hold the steering wheel.
# The small things only need the right arm
func carry_part(skeleton : Skeleton3D):
	if PLAYER.carried == null:
		return

	var pose = BODY_ANIMATION.get_animation("Drive")
	if PLAYER.carried.is_small and PLAYER.cables == null:
		pose = HOLD_THING
	if is_lighting() and skeleton == SKELETON: # You already see your hands, so the arms on your body stay along the sides
		pose = BODY_ANIMATION.get_animation("policeman_caught")
	var raised = PLAYER.carried.raised # 0 is down at your side, 1 is in front of you
	var first_arm = skeleton.find_bone("Shoulder_L")
	var first_leg = skeleton.find_bone("Thigh_L") # All the bones in between are arms and fingers
	for track in pose.get_track_count():
		var bone = skeleton.find_bone(pose.track_get_path(track).get_subname(0))
		if bone >= first_arm and bone < first_leg and pose.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var turn = pose.rotation_track_interpolate(track, 1.0)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(turn, raised))

# Points the left arm at the place on the vehicle where you hold on. The bones point along their own y
func reach_for_vehicle(skeleton : Skeleton3D):
	if PLAYER.SKATING.vehicle == null:
		return
	var hand = skeleton.to_local(PLAYER.SKATING.vehicle.to_global(PLAYER.SKATING.hand_place))
	for bone_name in ["UpperArm_L", "Forearm_L"]:
		var bone = skeleton.find_bone(bone_name)
		var pose = skeleton.get_bone_global_pose(bone)
		var turn = Quaternion(pose.basis.y.normalized(), pose.origin.direction_to(hand))
		var parent = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * Basis(turn) * pose.basis).get_rotation_quaternion())

# The Thin One drags you, and you hold your flashlight in front of the camera
func is_lighting() -> bool:
	return PLAYER.is_dragged and PLAYER.carried != null and is_multiplayer_authority()

# The way the player is looking, compared to the body
func get_head_turn() -> Vector3:
	if PLAYER.is_down:
		return Vector3.ZERO
	var pitch = clamp(PLAYER._relative_pitch, deg_to_rad(-MAX_HEAD_PITCH), deg_to_rad(MAX_HEAD_PITCH))
	var yaw = 0.0 # On foot the whole body turns, so the head only has to look up and down
	if PLAYER.is_tazed or PLAYER.SKATING.vehicle != null:
		yaw = clamp(wrapf(PLAYER._relative_yaw - BODY.global_rotation.y, -PI, PI), deg_to_rad(-MAX_HEAD_YAW), deg_to_rad(MAX_HEAD_YAW))
	elif PLAYER.driving:
		yaw = clamp(PLAYER._relative_yaw, deg_to_rad(-MAX_HEAD_YAW), deg_to_rad(MAX_HEAD_YAW))
	return Vector3(pitch, yaw, 0)

# Turns the head after the animation has placed it
func turn_head():
	var bone = SKELETON.find_bone("Head")
	var pose = SKELETON.get_bone_pose_rotation(bone)
	SKELETON.set_bone_pose_rotation(bone, pose * Quaternion.from_euler(_head_turn))

# The hands go up in front of your face when the car hits something
func crash():
	var animation = "Crash"
	if is_on_vespa():
		animation = "Vespa/CrashDriver" if PLAYER.is_driver else "Vespa/CrashPassenger"
	BODY_ANIMATION.play(animation, 0.05)

# When the replay films you (Replay.gd), you can see your own head and belt, and not the hands in front of your camera
func show_whole_body():
	PLAYER.get_node("UserInterface").hide()
	PLAYER.CAMERA_POSITION.hide()
	BELT.show()
	BODY_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	HEAD_MODEL.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
