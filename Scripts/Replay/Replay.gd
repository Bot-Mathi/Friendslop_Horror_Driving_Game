extends Node

# Shows the clips from Recorder.gd when the game is over (GameComplete.gd). The game is paused, so nothing moves by itself.
# It puts the real cars, players and monsters back to where they were, and films them with a wildlife camera.
# It also plays the same sounds again, and you hear them from the camera.
#
# The camera hangs between the trees, and only where nothing blocks the view. It stays there and turns after the star
# of the clip. When it can't see them anymore, it cuts to another camera.
# It takes the one that can see the star for a long time, and as many of the other players as possible

signal finished

const LOOK_STEP = 5 # It checks the view for each 5 pictures in the clip. That is 4 times a second
const LOOK_AHEAD = 6 # The cameras hang around the place where the star is this many steps later
const TELEPORT_DISTANCE = 5.0 # Nobody moves this far between two pictures, so they respawned
const JUST_STARTED = 0.15 # Seconds. A sound that had only played for this long is played from the start
const MIDDLE = Vector3.UP # The positions are at the feet, but the camera looks at the middle
const STAR_WIDTH = 1.0 # Also this many meters to each side of the star has to be visible
const FRIEND_DISTANCE = 10.0 # It also tries to show the other players and the monsters who are this close to the star
const TREE_WIDTH = 8.0 # Trees further from the view than this can't block it

# How far away the cameras are, and how high they hang. It tries the first ones first
const CAMERA_PLACES = [Vector2(7, 3), Vector2(10, 4), Vector2(12, 7), Vector2(16, 5), Vector2(8, 11), Vector2(5, 16)]
const CAMERA_ROOM = 2.5 # Meters around the camera without any branches
const CAMERA_ANGLES = 12 # It tries this many all the way around

@export var closest : float = 4.0 # Meters. Closer than this, the star drives past too fast
@export var furthest : float = 28.0
@export var zoom_width : float = 9.0 # It zooms in until this many meters fit on the screen
@export var turn_speed : float = 8.0 # How fast the camera turns after the star

var _trees = [] # The trees near the star. Their triangles, and how to get from the world to the tree
var _triangles = {} # The triangles of each kind of tree
var _things = [] # Everything the recorder has filmed
var _ignored = [] # The things that can't block the view, because they move

var _clips = [] # The ones we haven't seen yet
var _pictures_per_second : float
var _clip : Dictionary # The one we watch now
var _star_places = [] # Where its star is in each picture
var _friends = [] # The groups it also tries to show
var _friend_places = [] # Where the other players and the monsters close to the star are in each picture
var _playing = {} # The sounds we hear right now
var _shots = [] # The cameras that film it. Each one is where it hangs, and the picture it starts at
var _next_shot : int = 0
var _time : float = 0.0 # How far we are in the clip, counted in pictures

@onready var CAMERA = $Camera
@onready var SCREEN = $Screen
@onready var TITLE = $Screen/Title
@onready var HELP_TEXT = $Screen/HelpText
@onready var NEXT_CLIP = $NextClip
@onready var VIDEO_SAVER = $VideoSaver

func _ready():
	SCREEN.hide()
	set_process(false)
	set_process_input(false)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		start_next_clip()
	elif event.is_action_pressed("interact") and not VIDEO_SAVER.is_saving:
		save_clip()

func play(recorder : Node):
	_clips = recorder.clips.filter(func(clip): return is_instance_valid(clip.star)) # Otherwise the player has left the game
	_pictures_per_second = recorder.PICTURES_PER_SECOND
	_friends = ["Player"] + recorder.MONSTERS
	prepare_things(recorder.THINGS)
	CAMERA.make_current()
	SCREEN.show()
	set_process(true)
	set_process_input(true)
	start_next_clip()

# The best clip is first in the list, but we show it last
func start_next_clip():
	VIDEO_SAVER.finish()
	play_sounds({}) # Stops the sounds from the last clip
	if _clips.is_empty():
		SCREEN.hide()
		set_process(false)
		set_process_input(false)
		finished.emit()
		return
	TITLE.text = "WILDLIFE CAMERA " + str(_clips.size())
	_clip = _clips.pop_back()
	_star_places = get_star_places(_clip)
	_friend_places = get_friend_places(_clip, _star_places)
	_shots = find_shots(_star_places, _friend_places)
	_next_shot = 0
	_time = 0.0
	HELP_TEXT.show()
	NEXT_CLIP.play() # Last, because it takes a moment to find the cameras

# The clip starts over from the same cameras, and is saved while you watch it again (VideoSaver.gd)
func save_clip():
	play_sounds({})
	_next_shot = 0
	_time = 0.0
	HELP_TEXT.hide() # So it is not in the video
	VIDEO_SAVER.start()

func _process(delta: float) -> void:
	var i = int(_time)
	if i >= _clip.pictures.size() - 1:
		start_next_clip()
		return
	show_picture(_clip.pictures[i], _clip.pictures[i + 1], _time - i)
	play_sounds(_clip.pictures[i])

	var look_at = _star_places[i]
	if _star_places[i].distance_to(_star_places[i + 1]) < TELEPORT_DISTANCE:
		look_at = _star_places[i].lerp(_star_places[i + 1], _time - i)
	var is_new_shot = _next_shot < _shots.size() and i >= _shots[_next_shot].start
	if is_new_shot:
		CAMERA.global_position = _shots[_next_shot].place
		_next_shot += 1
	move_camera(look_at, get_width(i), is_new_shot)
	_time += min(delta, 0.1) * _pictures_per_second # It takes a moment to find the cameras, and then delta is too high

# The game is over, so we can change everything we want
func prepare_things(groups : Array):
	for group in groups:
		_things.append_array(get_tree().get_nodes_in_group(group))
	for thing in _things:
		thing.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_ignored.append(thing.get_rid())
		for body in thing.find_children("*", "CollisionObject3D", true, false):
			_ignored.append(body.get_rid())
		for sound in thing.find_children("*", "AudioStreamPlayer3D", true, false):
			sound.process_mode = Node.PROCESS_MODE_ALWAYS # Otherwise they are silent, because the game is paused
			sound.stop()
			sound.stream_paused = false
		if thing.is_in_group("Part"): # It could be inside a trunk or in a hand right now
			thing.reparent(get_tree().current_scene)
		if thing.is_in_group("Player"):
			thing.PLAYER_ANIMATION.show_whole_body()

# ---- Putting everything back ----

# The blend is how far it is from the first picture to the next. 0 is the first, and 1 is the next
func show_picture(picture : Dictionary, next_picture : Dictionary, blend : float):
	for thing in _things:
		if not is_instance_valid(thing):
			continue
		thing.visible = thing in picture
		if thing in picture:
			show_pose(thing, picture[thing], next_picture.get(thing, picture[thing]), blend)

func show_pose(thing : Node3D, pose : Dictionary, next_pose : Dictionary, blend : float):
	if pose.place.origin.distance_to(next_pose.place.origin) > TELEPORT_DISTANCE:
		next_pose = pose
	thing.global_transform = mix(pose.place, next_pose.place, blend)
	if pose.models.size() != next_pose.models.size(): # The moths came or left
		next_pose = pose
	var first_bone = 0
	for i in pose.models.size():
		var model = pose.models[i]
		model.visible = pose.visible[i]
		model.transform = mix(pose.places[i], next_pose.places[i], blend)
		if model is Skeleton3D:
			for bone in model.get_bone_count():
				model.set_bone_pose(bone, mix(pose.bones[first_bone + bone], next_pose.bones[first_bone + bone], blend))
			first_bone += model.get_bone_count()

func mix(from : Transform3D, to : Transform3D, blend : float) -> Transform3D:
	return from if from == to else from.interpolate_with(to, blend)

# ---- The sounds ----

# Starts the sounds that are new in this picture, and stops the ones that are not in it
func play_sounds(picture : Dictionary):
	var sounds = {}
	for thing in _things:
		if is_instance_valid(thing) and thing in picture:
			sounds.merge(picture[thing].sounds)

	for sound in _playing:
		if not sound in sounds:
			sound.stop()
	for sound in sounds:
		var saved = sounds[sound]
		sound.global_position = saved.place
		sound.volume_linear = saved.volume
		sound.max_db = saved.max_db
		sound.pitch_scale = saved.pitch
		if not sound in _playing or _playing[sound].id != saved.id:
			sound.play(0.0 if saved.time < JUST_STARTED else saved.time)
	_playing = sounds

# ---- The camera ----

# How many meters have to fit on the screen, so you can also see the friends
func get_width(i : int) -> float:
	var width = zoom_width
	for place in _friend_places[i]:
		width = max(width, place.distance_to(_star_places[i]) * 2 + 2)
	return width

func move_camera(look_at : Vector3, width : float, is_new_shot : bool):
	var goal = CAMERA.global_transform.looking_at(look_at)
	var distance = CAMERA.global_position.distance_to(look_at)
	var zoom = clamp(rad_to_deg(2 * atan(width / 2 / distance)), 20.0, 75.0)
	var speed = 1.0 if is_new_shot else min(turn_speed * get_process_delta_time(), 1.0)
	CAMERA.global_basis = CAMERA.global_basis.orthonormalized().slerp(goal.basis, speed)
	CAMERA.fov = lerp(CAMERA.fov, zoom, speed)

# Where the star is in each picture
func get_star_places(clip : Dictionary) -> Array:
	var places = []
	for picture in clip.pictures:
		if clip.star in picture:
			places.append(picture[clip.star].place.origin + MIDDLE)
		elif not places.is_empty():
			places.append(places[-1])
		else:
			places.append(clip.star.global_position + MIDDLE)
	return places

func get_friend_places(clip : Dictionary, star_places : Array) -> Array:
	var clip_friends = []
	for group in _friends:
		clip_friends.append_array(get_tree().get_nodes_in_group(group))
	clip_friends.erase(clip.star)

	var places = []
	for i in clip.pictures.size():
		places.append([])
		for friend in clip_friends:
			if friend in clip.pictures[i]:
				var place = clip.pictures[i][friend].place.origin + MIDDLE
				if place.distance_to(star_places[i]) < FRIEND_DISTANCE:
					places[i].append(place)
	return places

# Each camera gets one point for each step it can see the star, and one more for each friend it can see.
# It takes the best one. When that camera can't see the star anymore, it finds the next one
func find_shots(star_places : Array, friend_places : Array) -> Array:
	var steps = []
	var friends = []
	for i in range(0, star_places.size(), LOOK_STEP):
		steps.append(star_places[i])
		friends.append(friend_places[i])

	var shots = []
	var step = 0
	while step < steps.size():
		var middle = steps[min(step + LOOK_AHEAD, steps.size() - 1)]
		if middle.distance_to(steps[step]) > furthest: # They respawned
			middle = steps[step]
		find_near_trees(middle)

		var best_place = steps[step] + Vector3(1, 10, 1) # Right above, if there is no clear view anywhere
		var best_time = 1
		var best_points = 1
		for place in get_camera_places(middle):
			var time = 0
			var points = 0
			while step + time < steps.size() and can_see(place, steps[step + time]):
				points += 1 + friends[step + time].filter(func(friend): return is_clear(place, friend)).size()
				time += 1
			if points > best_points and has_room(place):
				best_points = points
				best_time = time
				best_place = place
		shots.append({"start": step * LOOK_STEP, "place": best_place})
		step += best_time
	return shots

func get_camera_places(middle : Vector3) -> Array:
	var places = []
	var first_angle = randf_range(0, TAU)
	for camera_place in CAMERA_PLACES:
		for i in CAMERA_ANGLES:
			var side = Vector3.FORWARD.rotated(Vector3.UP, first_angle + TAU * i / CAMERA_ANGLES)
			places.append(middle + side * camera_place.x + Vector3.UP * camera_place.y)
	return places

# The middle of the star and both sides of it
func can_see(place : Vector3, star_place : Vector3) -> bool:
	var distance = place.distance_to(star_place)
	if distance < closest or distance > furthest:
		return false
	var side = place.direction_to(star_place).cross(Vector3.UP).normalized() * STAR_WIDTH
	return is_clear(place, star_place) and is_clear(place, star_place + side) and is_clear(place, star_place - side)

# There can't be a branch right in front of the camera, no matter which way it turns
func has_room(place : Vector3) -> bool:
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if not is_clear(place + Vector3(x, y, z).normalized() * CAMERA_ROOM, place):
					return false
	return true

func is_clear(place : Vector3, star_place : Vector3) -> bool:
	# The ground, the trunks and the houses. 16 is the bushes and the fences
	var ray = PhysicsRayQueryParameters3D.create(star_place, place, 1 + 16, _ignored)
	ray.collide_with_areas = true
	if not CAMERA.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false

	# The branches have no collision, so we have to look at their triangles
	for tree in _trees:
		if not tree.triangles.intersect_segment(tree.to_tree * star_place, tree.to_tree * place).is_empty():
			return false
	return true

func find_near_trees(middle : Vector3):
	_trees.clear()
	for tree in get_tree().get_nodes_in_group("Tree"):
		if tree.global_position.distance_to(middle) < furthest + TREE_WIDTH:
			var model = tree.get_child(0)
			if not model.mesh in _triangles:
				_triangles[model.mesh] = model.mesh.generate_triangle_mesh()
			_trees.append({"triangles": _triangles[model.mesh], "to_tree": model.global_transform.affine_inverse()})
