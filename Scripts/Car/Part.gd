extends RigidBody3D

# A part that fell off a car. Everyone lets it fly on their own computer, and when it lies still, the host tells everyone where.
# Then it sleeps until something hits it, so many parts on the ground cost almost nothing

const SHINE = preload("res://Scenes/Car/Part_Shine.tres")
const SMALLEST_SIZE = 0.15 # Meters. The small parts are easier to look at when their box is a bit bigger
const CARRY_POSITION = Vector3(0, -0.55, -0.75) # In front of the eyes of the one who carries it

var type : String # The name of the part, like "Engine"
var is_dead : bool = false # Only for batteries
var carrier : CharacterBody3D # The player who carries it

@onready var SHAPE = $CollisionShape3D

# Looks just like the part on the car. The seat is also inside the door, but we only want the models
func copy_model(part : Node3D):
	var model = part.duplicate(0) # 0 means without the scripts
	for child in model.get_children():
		if child is MeshInstance3D:
			child.material_override = null
			child.material_overlay = SHINE
		else:
			child.free()
	model.get_child(0).transform = Transform3D() # The door or the hood could be open
	model.show()
	add_child(model)

	# The parts on the Vespa are smaller. The model gets the size, because a RigidBody can't have one
	global_transform = part.global_transform.orthonormalized()
	model.transform = Transform3D(Basis.from_scale(part.global_basis.get_scale()), Vector3.ZERO)

	# Put the box around the model, with the middle of it in the middle of this node
	var box = model.transform * model.get_child(0).get_aabb()
	global_position = to_global(box.get_center())
	model.position = -box.get_center()
	SHAPE.shape.size = box.size.max(Vector3.ONE * SMALLEST_SIZE)

func get_color():
	return get_child(-1).get_child(0).get_instance_shader_parameter("paint_color")

# Godot lets it sleep when it lies still, and wakes it up when something hits it
func _on_sleeping_state_changed():
	if is_multiplayer_authority() and sleeping and carrier == null:
		lie_still.rpc(global_transform)

@rpc
func lie_still(place : Transform3D):
	if carrier == null:
		global_transform = place

# ---- Carrying ----

func pick_up(player : CharacterBody3D):
	carrier = player
	freeze = true
	SHAPE.disabled = true

func drop():
	linear_velocity = carrier.velocity
	carrier = null
	freeze = false
	SHAPE.disabled = false
	sleeping = false # It slept on the ground before you picked it up. Without this, it would float in the air

func _process(_delta: float) -> void:
	if carrier == null:
		return
	var view = Basis.from_euler(Vector3(carrier._relative_pitch, carrier._relative_yaw, 0))
	global_position = carrier.CAMERA_POSITION.global_position + view * CARRY_POSITION
	global_basis = view * get_carry_turn()

# Carry it with the flat side up and the long side across, so you can see over it
func get_carry_turn() -> Basis:
	var size = SHAPE.shape.size
	if size.x < size.y and size.x < size.z: # Doors and wheels stand up, so lay them down
		return Basis(Vector3.UP, deg_to_rad(90)) * Basis(Vector3.BACK, deg_to_rad(90))
	return Basis()
