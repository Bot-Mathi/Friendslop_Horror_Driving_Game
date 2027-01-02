extends GPUParticles3D

# Particles that look like moths. They cost much less than real models, but they have no animations, so the shader flaps their wings

@export var moth : PackedScene

func _ready():
	var model = moth.instantiate()
	draw_pass_1 = model.find_child("Moth").mesh
	material_override.set_shader_parameter("picture", draw_pass_1.surface_get_material(0).albedo_texture)
	model.free()
