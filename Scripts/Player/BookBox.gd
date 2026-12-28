extends Control

# One box in the book. It is a part, a switch, or one of the choices when there is more than one of a part.
# PartBox.tscn and SwitchBox.tscn use this script. Book.gd makes the boxes and decides what is in them

const INK = Color(0.16, 0.13, 0.1)
const RED = Color(0.64, 0.14, 0.1)
const DASH = 8.0 # The length of the small lines around a dead box

var parts = [] # The parts on the vehicle this box shows. It is empty for a switch
var switch_name : String = ""

var is_dead : bool = false # The part is gone, or the switch doesn't work. It is gray with a dashed line
var is_looked_at : bool = false

func _process(_delta: float) -> void:
	queue_redraw()

func _draw():
	var line = 5.0 if is_looked_at else 2.5
	var color = RED if is_looked_at else INK
	if not is_dead:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.97, 0.88, 0.3))
		draw_rect(Rect2(Vector2.ZERO, size), color, false, line)
		return

	color.a = 0.35
	var corners = [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, line, DASH)
