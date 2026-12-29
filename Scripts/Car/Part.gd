extends RigidBody3D

# Everything you can pick up: The parts that fell off a car, and the tools (Scenes/Items).
# Everyone lets it fly on their own computer, and when it lies still, the host tells everyone where.
# Then it sleeps until something hits it, so many parts on the ground cost almost nothing.
# The small things are held in one hand and fit on the belt. When it hangs on the belt or lies in a trunk (Storage.gd),
# it is a child of that place, so it moves together with it

const GLOW = preload("res://Scenes/Car/Part_Glow.tres")
const OUTLINE_SIZE = 0.01 # How thick the glowing outline is, in meters
const SMALLEST_SIZE = 0.15 # Meters. The small parts are easier to look at when their box is a bit bigger
const CARRY_POSITION = Vector3(0, -0.55, -0.75) # In front of the eyes of the one who carries it
const RAISE_TIME = 0.35 # Seconds it takes to get it up in front of you
const GROUND_LAYERS = [2 + 128, 33] # The collision layer and mask when it lies on the ground. Only loose parts are on 128
const STORED_LAYERS = [64, 0] # The same in a trunk. Nothing can hit it there, but the player can look at it

const SMALL_THINGS = ["Flashlight", "Crowbar", "Frying_Pan", "Cables", "Headlight", "Side_Mirror", "Number_Plate", "Horn", "Wiper", "Key", "Rollerblades"]

@export var type : String # The name of the part, like "Engine"
var is_dead : bool = false # Only for batteries
var carrier : CharacterBody3D # The player who carries it
var storage : Node3D # The trunk or the crate it lies in
var outlines = [] # The glowing edge around each model. You only see it on the ground, where a thing is hard to find
var raised : float = 0.0 # 0 is down at your side, and 1 is in front of you. The arms follow it (PlayerAnimation.gd)

var picture : String: # Its picture in the inventory. A part from a car has the same picture as in the book
	get: return type if picture == "" else picture
var is_small : bool:
	get: return type in SMALL_THINGS

@onready var SHAPE = $CollisionShape3D
@onready var GRIP = $Grip # Where the hand holds it. The thumb is up (y), and it points forward (-z)
@onready var HANG = $Hang # Where it hangs on the belt

func _ready():
	add_outlines()

# An outline is a copy of the model that is a bit bigger and turned inside out, so you only see the edge of it
func add_outlines():
	for model in find_children("*", "MeshInstance3D", true, false):
		var outline = MeshInstance3D.new()
		outline.mesh = model.mesh.create_outline(OUTLINE_SIZE)
		outline.material_override = GLOW
		outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var size = model.get_aabb().size
		outline.set_instance_shader_parameter("push_back", min(size.x, size.y, size.z) / 2)
		model.add_child(outline)
		outlines.append(outline)

func show_outlines(on : bool):
	for outline in outlines:
		outline.visible = on

# Looks just like the part on the car. The seat is also inside the door, but we only want the models
func copy_model(part : Node3D):
	picture = part.scene_file_path.get_file().get_basename()
	var model = part.duplicate(0) # 0 means without the scripts
	for child in model.get_children():
		if child is MeshInstance3D:
			child.material_override = null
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
	GRIP.position.y = -box.size.y / 2 # You hold it at the bottom, and it hangs in the top
	HANG.position.y = box.size.y / 2
	add_outlines()

# The map calls this for the parts at the gas stations. It lies flat, and sleeps until something hits it
func lie_on(place : Transform3D):
	var turn = get_turn(Vector3.RIGHT, Vector3.UP)
	var height = (turn * SHAPE.shape.size).abs().y / 2
	global_transform = place * Transform3D(turn, Vector3.UP * height)
	sleeping = true

func get_color():
	return get_child(-1).get_child(0).get_instance_shader_parameter("paint_color")

# Godot lets it sleep when it lies still, and wakes it up when something hits it
func _on_sleeping_state_changed():
	if is_multiplayer_authority() and sleeping and not freeze:
		lie_still.rpc(global_transform)

@rpc
func lie_still(place : Transform3D):
	if not freeze: # It is frozen when someone has it
		global_transform = place

# ---- Carrying ----

func pick_up(player : CharacterBody3D):
	carrier = player
	storage = null
	raised = 0.0
	freeze = true
	SHAPE.disabled = true
	show_outlines(false)
	if is_small:
		move_to(player.PLAYER_ANIMATION.HAND, GRIP)
	else:
		reparent(player.MAP)

func hang_on_belt(slot : Node3D):
	move_to(slot, HANG)

# Moves it so the grip, or the place it hangs in, is exactly there
func move_to(place : Node3D, holder : Marker3D):
	reparent(place)
	transform = holder.transform.affine_inverse()
	reset_physics_interpolation()

func drop():
	var player = carrier
	let_go(player.MAP, player.velocity)
	global_transform = get_carry_place(player) # The hand is not in the same place on every computer
	reset_physics_interpolation()

# It lies in a trunk. The place is seen from the trunk
func store(new_storage : Node3D, place : Transform3D):
	carrier = null
	storage = new_storage
	freeze = true
	SHAPE.disabled = false
	show_outlines(false)
	collision_layer = STORED_LAYERS[0]
	collision_mask = STORED_LAYERS[1]
	reparent(storage)
	transform = place
	reset_physics_interpolation()

# From now on it falls by itself
func let_go(map : Node, velocity : Vector3):
	carrier = null
	storage = null
	reparent(map)
	collision_layer = GROUND_LAYERS[0]
	collision_mask = GROUND_LAYERS[1]
	show_outlines(true)
	SHAPE.disabled = false
	freeze = false
	linear_velocity = velocity
	sleeping = false # It slept on the ground before you picked it up. Without this, it would float in the air

func _physics_process(delta: float) -> void:
	if carrier == null:
		return
	raised = move_toward(raised, 1.0, delta / RAISE_TIME)
	if not is_small: # The small things are already in the hand
		global_transform = get_carry_place(carrier).translated(Vector3.DOWN * 0.5 * (1 - raised))

func get_carry_place(player : CharacterBody3D) -> Transform3D:
	var view = Basis.from_euler(Vector3(player._relative_pitch, player._relative_yaw, 0))
	return Transform3D(view * get_carry_turn(), player.CAMERA_POSITION.global_position + view * CARRY_POSITION)

# Carry it with the flat side up and the long side across, so you can see over it
func get_carry_turn() -> Basis:
	var size = SHAPE.shape.size
	if size.x < size.y and size.x < size.z: # Doors and wheels stand up, so lay them down
		return Basis(Vector3.UP, deg_to_rad(90)) * Basis(Vector3.BACK, deg_to_rad(90))
	return Basis()

# Turns it so the longest side points one way, and the thinnest side points another way
func get_turn(long_way : Vector3, thin_way : Vector3) -> Basis:
	var size = SHAPE.shape.size
	var longest = size.max_axis_index()
	var thinnest = size.min_axis_index()
	if longest == thinnest: # All the sides are the same
		return Basis()
	var turn = Basis()
	turn[longest] = long_way
	turn[thinnest] = thin_way
	var last = 3 - longest - thinnest
	turn[last] = turn[(last + 1) % 3].cross(turn[(last + 2) % 3])
	return turn
