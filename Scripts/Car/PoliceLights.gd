extends Node3D

# Blinks the lights on the roof of the police car. First red, then blue.
# While the EMP charges they are only blue, and right after the blast they are off

const OUTSIDE = ["Body", "Police_Hood", "Trunk_Lid"] # The models the lights on the roof can shine on

@export var car_model : Node3D
@export var blink_time : float = 0.35 # Seconds each color is on

var _time : float = 0.0

@onready var CAR = car_model.get_parent()

# The glowing glass. The light that shines on the forest is inside it, so it is hidden together with the glass
@onready var RED_LIGHT = $Red_Light
@onready var BLUE_LIGHT = $Blue_Light

func _ready():
	# The lights have no shadows, because shadows are slow. Without this they shine through the roof and into your eyes.
	# They only shine on layer 1, so everything inside the car goes on layer 2
	for model in car_model.find_children("*", "MeshInstance3D", true, false):
		if not model.name in OUTSIDE:
			model.layers = 2

func _process(delta: float) -> void:
	_time += delta
	var lights_on = CAR.is_on("Siren light") and not CAR.EMP.is_quiet()
	var is_red = fmod(_time, blink_time * 2) < blink_time and not CAR.EMP.is_charging()
	RED_LIGHT.visible = lights_on and is_red
	BLUE_LIGHT.visible = lights_on and not is_red
