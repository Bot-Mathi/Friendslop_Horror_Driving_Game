extends Node3D

@export var broken_chance : float = 0.25 # 0 is never, 1 is always
@export var flicker_chance : float = 0.35

@export_group("Nodes")
@export var light : Light3D
@export var light_beam : MeshInstance3D
@export var glass : MeshInstance3D
@export var glowing_glass : Material

var _flicker_timer : float = 0.0

func _ready():
	light.add_to_group("Light") # The Thin One is afraid of these
	var luck = randf()
	var is_broken = luck < broken_chance
	var is_flickering = not is_broken and luck < broken_chance + flicker_chance

	turn_on(not is_broken)
	set_process(is_flickering) # Only the flickering lights need to run _process

func _process(delta: float) -> void:
	_flicker_timer -= delta
	if _flicker_timer <= 0:
		turn_on(not light.visible)
		# Mostly quick blinks, but sometimes it stays on for a while
		_flicker_timer = randf_range(0.03, 0.15)
		if light.visible and randf() < 0.3:
			_flicker_timer = randf_range(0.5, 4.0)

func turn_on(on : bool):
	light.visible = on
	light_beam.visible = on
	glass.material_override = glowing_glass if on else null
