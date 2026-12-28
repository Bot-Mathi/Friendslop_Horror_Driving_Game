extends CenterContainer

var DOT_RADIUS : float = 3.0
var DOT_COLOR : Color = Color.WHITE
var CIRCLE_RADIUS : float = 14.0
var CIRCLE_WIDTH : float = 3.0

var fill : float = 0.0: # How much of the circle is filled, from 0 to 1
	set(value):
		fill = value
		queue_redraw()

func _ready():
	queue_redraw()

func _draw():
	DOT_COLOR.a = 0.5
	draw_circle(size / 2, DOT_RADIUS, DOT_COLOR)

	# Starts at the top and goes around like a clock
	if fill > 0:
		var start = deg_to_rad(-90)
		draw_arc(size / 2, CIRCLE_RADIUS, start, start + TAU * fill, 64, Color.WHITE, CIRCLE_WIDTH, true)
