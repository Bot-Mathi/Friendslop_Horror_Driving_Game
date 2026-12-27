extends CenterContainer

var DOT_RADIUS : float = 3.0
var DOT_COLOR : Color = Color.WHITE

func _ready():
	queue_redraw()

func _draw():
	DOT_COLOR.a = 0.5
	draw_circle(Vector2(0,0), DOT_RADIUS, DOT_COLOR)
