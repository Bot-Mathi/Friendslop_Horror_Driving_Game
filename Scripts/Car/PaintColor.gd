@tool # Shows the color in the editor too
extends Node3D

# Paints the car or the Vespa, and all the parts that are on it

@export var color : Color = Color(0.28, 0.33, 0.24):
	set(new_color):
		color = new_color
		paint()

# Models that have another color than the rest, like the white doors on the police car.
# Write the name of the model, and then its color
@export var other_colors : Dictionary[String, Color] = {}:
	set(new_colors):
		other_colors = new_colors
		paint()

func _ready():
	paint()

func paint():
	for model in find_children("*", "MeshInstance3D", true, false):
		model.set_instance_shader_parameter("paint_color", other_colors.get(model.name, color))
