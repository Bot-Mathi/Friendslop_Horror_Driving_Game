extends Node3D

# Spreads one kind of plant over the whole forest. This node has to be below the Map node.
# Each square of the forest gets one MultiMesh for each model, because that is
# much faster to draw than one node for each plant

@export var map : Node3D
@export var models : Array[PackedScene]
@export var material : ShaderMaterial # Empty uses the colors of the model, and has no wind
@export var square_size : float = 40.0 # Meters. Smaller squares are better for thick plants, because fewer are drawn behind the camera
@export var plants_per_square : int = 300
@export var view_distance : float = 45.0 # Lower is faster
@export var road_distance : float = 1.0 # How far from the edge of the road the plants start
@export var amount_on_mud : float = 0.1 # 0 is nothing on the mud, 1 is just as much as on the grass
@export var smallest : float = 0.7
@export var biggest : float = 1.4

var _meshes = []

func _ready():
	for model in models:
		var scene = model.instantiate()
		_meshes.append(scene.get_child(0).mesh)
		scene.free()
	if material:
		material.set_shader_parameter("view_distance", view_distance)
		material.set_shader_parameter("palette", _meshes[0].surface_get_material(0).albedo_texture)

	for x in range(-map.map_width / 2, map.map_width / 2, square_size):
		for z in range(-map.map_length / 2, map.map_length / 2, square_size):
			fill_square(Vector2(x, z))

func fill_square(corner : Vector2):
	var plants = [] # One list for each model
	for mesh in _meshes:
		plants.append([])

	for i in plants_per_square:
		var pos = corner + Vector2(randf(), randf()) * square_size
		if can_grow(pos):
			var plant = map.get_ground_transform(pos, randf_range(0, TAU))
			plants.pick_random().append(plant.scaled_local(Vector3.ONE * randf_range(smallest, biggest)))

	for i in _meshes.size():
		if plants[i].size() > 0:
			add_plants(_meshes[i], plants[i])

func can_grow(pos : Vector2) -> bool:
	if not map.is_inside(pos):
		return false
	var i = map.get_index_near(pos)
	if map._road_distances[i] < map.road_width / 2 + road_distance or map._trail_distances[i] < map.trail_width / 2:
		return false
	return map.get_mud(pos) < 0 or randf() < amount_on_mud

func add_plants(mesh : Mesh, transforms : Array):
	var plants = MultiMeshInstance3D.new()
	plants.multimesh = MultiMesh.new()
	plants.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	plants.multimesh.mesh = mesh
	plants.multimesh.instance_count = transforms.size()
	for i in transforms.size():
		plants.multimesh.set_instance_transform(i, transforms[i])

	plants.material_override = material
	plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plants.visibility_range_end = view_distance + square_size * 0.7 # It is measured from the middle of the square
	add_child(plants)
