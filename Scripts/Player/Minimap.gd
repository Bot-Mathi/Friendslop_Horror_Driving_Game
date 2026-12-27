extends SubViewportContainer

# The camera hangs high above the player and films straight down. North is always up.
# It is higher than the trees can be seen from, so they don't cover the roads on the map

const CAMERA_HEIGHT = 200.0
const DOT_RADIUS = 5.0
const CONE_POINTS = 12 # How many points the round end of a view cone has

@export var meters_shown : float = 140.0 # How much of the world fits on the map. Higher is more zoomed out
@export var show_debug : bool = true # Shows everything with a MapMarker. Turn it off when the game is done
@export var player_color : Color = Color(0.26, 0.52, 0.96)
@export var car_color : Color = Color(1.0, 0.6, 0.1)

@onready var PLAYER = owner # The player scene this map is inside
@onready var CAMERA = $SubViewport/Camera3D

func _process(_delta: float) -> void:
	CAMERA.position = PLAYER.global_position + Vector3.UP * CAMERA_HEIGHT
	CAMERA.size = meters_shown
	queue_redraw()

# Everything here is drawn on top of the picture from the camera
func _draw():
	if show_debug:
		for marker in get_tree().get_nodes_in_group("MapMarker"):
			draw_marker(marker)

	for car in get_tree().get_nodes_in_group("Car"):
		# The car you sit in is already shown as the arrow
		if not PLAYER.driving or car != PLAYER.car:
			draw_car(car)

	if PLAYER.driving:
		draw_arrow(size / 2, get_map_direction(PLAYER.car))
	else:
		draw_circle(size / 2, DOT_RADIUS + 2, Color.WHITE)
		draw_circle(size / 2, DOT_RADIUS, player_color)

	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK, false, 4.0)

func draw_arrow(pos : Vector2, direction : Vector2):
	var side = direction.orthogonal()
	var arrow = [
		pos + direction * 12,
		pos - direction * 9 + side * 9,
		pos - direction * 4,
		pos - direction * 9 - side * 9,
	]
	draw_colored_polygon(arrow, player_color)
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
	if marker.view_distance > 0:
		var direction = get_map_direction(marker) * marker.view_distance * get_pixels_per_meter()
		var half_angle = deg_to_rad(marker.view_angle) / 2
		var cone = [pos]
		for i in CONE_POINTS:
			var angle = lerp(-half_angle, half_angle, i / (CONE_POINTS - 1.0))
			cone.append(pos + direction.rotated(angle))
		draw_colored_polygon(cone, Color(marker.color, 0.3))

	draw_circle(pos, DOT_RADIUS, marker.color)
	draw_string(get_theme_default_font(), pos + Vector2(8, 5), marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)

func get_pixels_per_meter() -> float:
	return size.x / meters_shown

# From a position in the world to a position on the map
func get_map_position(world_position : Vector3) -> Vector2:
	var offset = world_position - PLAYER.global_position
	return size / 2 + Vector2(offset.x, offset.z) * get_pixels_per_meter()

# The way something is facing, seen from above
func get_map_direction(node : Node3D) -> Vector2:
	var forward = -node.global_basis.z
	return Vector2(forward.x, forward.z).normalized()
