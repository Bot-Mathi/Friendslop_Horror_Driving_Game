extends Control

# The camera hangs high above the forest and takes one picture of all of it when the game starts.
# After that we only move the picture, because filming the forest all the time is slow. North is always up.
# The camera is higher than the trees can be seen from, so they don't cover the roads on the map

const CAMERA_HEIGHT = 200.0
const DOT_RADIUS = 5.0
const TEXT_SIZE = 12
const EDGE = Vector2(14, 14) # How far from the edge of the map your friends stay
const BIG_MAP_SPACE = 20.0 # Pixels above and below the big map
const OUTSIDE_COLOR = Color(0.1, 0.1, 0.1) # Outside the forest
const CONE_POINTS = 12 # How many points the round end of a view cone has

@export var meters_shown : float = 140.0 # How much of the world fits on the map. Higher is more zoomed out
@export var show_enemies : bool = true # Shows the enemies and what they can see. Turn it off when the game is done
@export var player_color : Color = Color(0.26, 0.52, 0.96)
@export var friend_color : Color = Color(0.75, 0.35, 0.95)
@export var car_color : Color = Color(1.0, 0.6, 0.1)

var _is_big : bool = false # The big map shows the entire forest
var _small_rect : Rect2 # Where the small map is, so we can put it back

@onready var PLAYER = owner # The player scene this map is inside
@onready var MAP = PLAYER.get_node("../../Map")
@onready var PICTURE = $SubViewport
@onready var CAMERA = $SubViewport/Camera3D

func _ready():
	if not is_multiplayer_authority():
		queue_free() # You only need your own map, not the ones your friends have
		return

	CAMERA.position = Vector3.UP * CAMERA_HEIGHT
	CAMERA.size = MAP.map_length
	PICTURE.size = Vector2(MAP.map_width, MAP.map_length) * get_pixels_per_meter()

	# The cars move, so they can't be in the picture
	var cars = get_tree().get_nodes_in_group("Car")
	for car in cars:
		car.hide()
	await RenderingServer.frame_post_draw # Now the picture is taken
	for car in cars:
		car.show()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		_is_big = not _is_big
		if _is_big:
			open_big_map()
		else:
			size = _small_rect.size # The size has to come first, because it also moves the map
			position = _small_rect.position

# Make the map as high as the screen, and put it in the middle
func open_big_map():
	_small_rect = get_rect()
	var screen = get_parent_control().size
	var height = screen.y - BIG_MAP_SPACE * 2
	size = Vector2(height * MAP.map_width / MAP.map_length, height)
	position = (screen - size) / 2

func _process(_delta: float) -> void:
	queue_redraw()

func _draw():
	draw_picture()

	for car in get_tree().get_nodes_in_group("Car"):
		# A car with a player in it is already shown as an arrow. The policemen have the id -1
		if car.driver <= 0 and car.passenger <= 0:
			draw_car(car)

	for marker in get_tree().get_nodes_in_group("MapMarker"):
		if marker.visible and (show_enemies or not marker.is_enemy):
			draw_marker(marker)

	for friend in PLAYER.get_parent().get_children():
		if friend is CharacterBody3D and friend != PLAYER: # The waiting screen is also in there
			draw_player(friend, friend_color)
	draw_player(PLAYER, player_color)

	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK, false, 4.0)

func draw_picture():
	draw_rect(Rect2(Vector2.ZERO, size), OUTSIDE_COLOR)
	var corner = get_map_position(Vector3(-MAP.map_width / 2, 0, -MAP.map_length / 2))
	var picture_size = Vector2(MAP.map_width, MAP.map_length) * get_pixels_per_meter()
	draw_texture_rect(PICTURE.get_texture(), Rect2(corner, picture_size), false)

# A dot when they walk, and an arrow when they sit in a car
func draw_player(player : CharacterBody3D, color : Color):
	# Friends who are far away stay at the edge of the map, so you can see which way they are
	var pos = get_map_position(player.global_position).clamp(EDGE, size - EDGE)
	if player.driving:
		draw_arrow(pos, get_map_direction(player.car), color)
	else:
		draw_circle(pos, DOT_RADIUS + 2, Color.WHITE)
		draw_circle(pos, DOT_RADIUS, color)

func draw_arrow(pos : Vector2, direction : Vector2, color : Color):
	var side = direction.orthogonal()
	var arrow = [
		pos + direction * 12,
		pos - direction * 9 + side * 9,
		pos - direction * 4,
		pos - direction * 9 - side * 9,
	]
	draw_colored_polygon(arrow, color)
	arrow.append(arrow[0]) # Go back to the start, so the outline is closed
	draw_polyline(arrow, Color.WHITE, 2.0)

func draw_car(car : Node3D):
	var pos = get_map_position(car.global_position)
	var front = get_map_direction(car) * 7
	var side = front.orthogonal() * 0.6
	var box = [pos + front + side, pos + front - side, pos - front - side, pos - front + side]
	draw_colored_polygon(box, car_color)
	box.append(box[0]) # Go back to the start, so the outline is closed
	draw_polyline(box, Color.WHITE, 2.0)

func draw_marker(marker : Node3D):
	var pos = get_map_position(marker.global_position)

	# The cone shows where it is looking, and how far it can see
	var view_size = marker.view_distance * get_pixels_per_meter()
	if marker.view_angle >= 360:
		draw_circle(pos, view_size, Color(marker.color, 0.3))
	elif view_size > 0:
		var direction = get_map_direction(marker) * view_size
		var half_angle = deg_to_rad(marker.view_angle) / 2
		var cone = [pos]
		for i in CONE_POINTS:
			var angle = lerp(-half_angle, half_angle, i / (CONE_POINTS - 1.0))
			cone.append(pos + direction.rotated(angle))
		draw_colored_polygon(cone, Color(marker.color, 0.3))

	draw_circle(pos, DOT_RADIUS, marker.color)

	var font = get_theme_default_font()
	var text_pos = pos + Vector2(8, marker.text_height)
	if Rect2(Vector2.ZERO, size).has_point(pos): # Move it to the left if it is too long to fit on the map
		var text_width = font.get_string_size(marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		text_pos.x = min(text_pos.x, size.x - text_width - 5)
	draw_string(font, text_pos, marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE)

func get_pixels_per_meter() -> float:
	if _is_big:
		return size.x / MAP.map_width
	return size.x / meters_shown

# From a position in the world to a position on the map
func get_map_position(world_position : Vector3) -> Vector2:
	var offset = world_position # The big map has the middle of the forest in the center
	if not _is_big:
		offset -= PLAYER.global_position # The small map has the player in the center
	return size / 2 + Vector2(offset.x, offset.z) * get_pixels_per_meter()

# The way something is facing, seen from above
func get_map_direction(node : Node3D) -> Vector2:
	var forward = -node.global_basis.z
	return Vector2(forward.x, forward.z).normalized()
