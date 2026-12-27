extends MeshInstance3D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func set_mesh_color(color : Color):
	var material := get_active_material(0) as StandardMaterial3D
	print_debug(material.get_class())
	if material:
		material = material.duplicate()
		set_surface_override_material(0, material)
		material.albedo_color = color
	else:
		print_debug("No StandardMaterial3D found")
