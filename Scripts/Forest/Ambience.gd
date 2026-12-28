extends Node3D

@export var leaves_per_second : float = 40.0
@export var leaf_distance : float = 15.0 # Only trees this close to the camera drop leaves
@export var leaf_height : float = 9.0 # How high above the ground the leaves start
@export var leaf_spread : float = 3.0 # How far from the trunk the leaves start

var _near_trees = []
var _leaf_timer : float = 0.0

@onready var LEAVES = $Leaves
@onready var ALL_TREES = get_tree().get_nodes_in_group("Tree")

func _process(delta: float) -> void:
	# Follow the camera, so there is always mist around the player
	var camera = get_viewport().get_camera_3d()
	if camera == null: # The players are not here yet
		return
	global_position = camera.global_position

	_leaf_timer += delta * leaves_per_second
	while _leaf_timer > 1:
		_leaf_timer -= 1
		if _near_trees.size() > 0:
			drop_leaf(_near_trees.pick_random())

# There are thousands of trees, so this only runs twice a second. The Timer node calls it
func find_near_trees():
	_near_trees.clear()
	for tree in ALL_TREES:
		if tree.global_position.distance_to(global_position) < leaf_distance:
			_near_trees.append(tree)

func drop_leaf(tree : Node3D):
	var pos = tree.global_position
	pos += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * leaf_spread
	pos.y += leaf_height * randf_range(0.5, 1.2)
	LEAVES.emit_particle(Transform3D(Basis(), pos), Vector3.ZERO, Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION)
